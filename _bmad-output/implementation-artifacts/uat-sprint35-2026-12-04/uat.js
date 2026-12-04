// Sprint 35 UAT walk (plan D-5): the persona's bookings, API reads,
// pictures and measurements, against a running server on the review seed
// (priv/demo/finding_surfaces_seed.exs).
//
//   PORTFOLIXIR_API_TOKEN=<the server's token> \
//     node uat.js <base_url> <before|after> <out_dir> [csv]
//   (csv defaults to the first slice's misread file, written into out_dir)
//
// STEPS=0,1,2,3,4,5 picks the steps (0 books the walk's synthetic rows over
// the API and is idempotent by name; the later steps read its ids from
// <out_dir>/state-<phase>.json). APPLY=0 leaves the two merges and the
// import unapplied. Every name, amount and date is synthetic.
//
// Steps:
//   1 the depot merge after a transfer from a third depot, with a collapse;
//   2 the cash merge after a 2:1 split, with a collapse;
//   3 the import preview of a CSV with a misread deposit, then again with a
//     set balance dated after its first rows, and the confirm;
//   4 the chart's cost-basis line beside the Holdings tab (1Y);
//   5 Wealth's „Daten als Tabelle“ first row beside the „Anfangswert“ card.
// German, light theme, device scale 2, UTC. 1200 × 900 as full pages;
// 393 × 852 screen by screen, because the bottom navigation is fixed.
"use strict";

const fs = require("fs");
const path = require("path");
// The repository's browser helpers and its Playwright (npm ci --prefix test/browser).
const TB = path.resolve(__dirname, "../../../test/browser") + "/";
const { chromium } = require(TB + "node_modules/playwright");
const { settle, visit } = require(TB + "settle");

const [base, phase, out, csvArg] = process.argv.slice(2);
if (!base || !phase || !out) {
  console.error("usage: node uat.js <base_url> <before|after> <out_dir> [csv]");
  process.exit(2);
}
const TOKEN = process.env.PORTFOLIXIR_API_TOKEN;
const STEPS = (process.env.STEPS || "0,1,2,3,4,5").split(",").map(Number);
const APPLY = process.env.APPLY !== "0";
fs.mkdirSync(out, { recursive: true });
const stateFile = path.join(out, `state-${phase}.json`);
const resultFile = path.join(out, `results-${phase}.json`);
const results = fs.existsSync(resultFile) ? JSON.parse(fs.readFileSync(resultFile)) : { phase, base, steps: {} };
const save = () => fs.writeFileSync(resultFile, JSON.stringify(results, null, 2));

const DESK = { width: 1200, height: 900 };
const PHONE = { width: 393, height: 852 };

// ---------------------------------------------------------------- the API

async function api(method, url, body) {
  const res = await fetch(base + "/api/v1" + url, {
    method,
    headers: { authorization: "Bearer " + TOKEN, "content-type": "application/json", accept: "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body)
  });
  const text = await res.text();
  let json;
  try { json = JSON.parse(text); } catch (_) { json = text; }
  return { status: res.status, json };
}

async function must(method, url, body) {
  const r = await api(method, url, body);
  if (r.status >= 300) throw new Error(`${method} ${url} → ${r.status} ${JSON.stringify(r.json)}`);
  return r.json.data;
}

const byName = (list, name) => list.find((x) => x.name === name);

async function ensureCash(name, portfolioId) {
  const found = byName(await must("GET", "/cash_accounts"), name);
  if (found) return found;
  return must("POST", "/cash_accounts", { cash_account: { name, currency_code: "EUR", portfolio_id: portfolioId } });
}

async function ensureDepot(name, portfolioId, cashId) {
  const found = byName(await must("GET", "/securities_accounts"), name);
  if (found) return found;
  return must("POST", "/securities_accounts", {
    securities_account: { name, portfolio_id: portfolioId, cash_account_id: cashId }
  });
}

async function ensureSecurity(name, isin) {
  const r = await must("GET", "/securities?query=" + encodeURIComponent(isin));
  const found = (Array.isArray(r) ? r : r.securities || []).find((s) => s.isin === isin);
  if (found) return found;
  return must("POST", "/securities", { security: { name, isin, currency_code: "EUR", asset_class: "equity" } });
}

let PID = null;
async function book(tx) {
  return must("POST", "/transactions", { transaction: { portfolio_id: PID, currency_code: "EUR", fees: "0", taxes: "0", ...tx } });
}

// A booking on a cash account the depot is not linked to (the API books a
// trade only on the depot's own account): link it for the booking, then back.
async function bookVia(depot, cashId, tx) {
  await must("PATCH", `/securities_accounts/${depot.id}`, { securities_account: { cash_account_id: cashId } });
  const row = await book({ ...tx, securities_account_id: depot.id, cash_account_id: cashId });
  await must("PATCH", `/securities_accounts/${depot.id}`, { securities_account: { cash_account_id: depot.cash_account_id } });
  return row;
}

// Weekly closes over the last year and a little more, synthetic.
function closes(from, to, fn) {
  const rows = [];
  for (let d = new Date(from + "T00:00:00Z"), i = 0; d <= new Date(to + "T00:00:00Z"); d.setUTCDate(d.getUTCDate() + 7), i++) {
    rows.push({ date: d.toISOString().slice(0, 10), close: fn(i).toFixed(2) });
  }
  return rows;
}

// Step 0: the walk's rows, booked once per database.
async function setup() {
  if (fs.existsSync(stateFile)) return JSON.parse(fs.readFileSync(stateFile));
  const portfolios = await must("GET", "/portfolios");
  const demo = byName(portfolios, "Demo Depot");
  const pid = demo.id;
  PID = pid;
  const s = { portfolio_id: pid };

  // 1. Three depots, three cash accounts. C buys 20 Talmont, transfers 10 to
  //    A; B buys 10; A sends 4 back to C. A and B each buy 5 Lindqvist on one
  //    day through B's cash account: an equal pair the merge may collapse.
  const cA = await ensureCash("UAT Verrechnung A", pid);
  const cB = await ensureCash("UAT Verrechnung B", pid);
  const cC = await ensureCash("UAT Verrechnung C", pid);
  for (const c of [cA, cB, cC]) await book({ type: "deposit", date: "2026-01-02", cash_account_id: c.id, gross_amount: "5000.00" });
  const dA = await ensureDepot("UAT Depot A", pid, cA.id);
  const dB = await ensureDepot("UAT Depot B", pid, cB.id);
  const dC = await ensureDepot("UAT Depot C", pid, cC.id);
  const talmont = await ensureSecurity("Talmont Werkzeug AG", "XS0000035011");
  const lindqvist = await ensureSecurity("Lindqvist Optik AB", "XS0000035029");
  await book({ type: "buy", date: "2026-02-02", securities_account_id: dC.id, cash_account_id: cC.id, security_id: talmont.id, quantity: "20", price: "40.00", gross_amount: "800.00" });
  await book({ type: "security_transfer", date: "2026-03-02", securities_account_id: dC.id, counter_securities_account_id: dA.id, security_id: talmont.id, quantity: "10" });
  await book({ type: "buy", date: "2026-04-01", securities_account_id: dB.id, cash_account_id: cB.id, security_id: talmont.id, quantity: "10", price: "60.00", gross_amount: "600.00" });
  await book({ type: "security_transfer", date: "2026-05-04", securities_account_id: dA.id, counter_securities_account_id: dC.id, security_id: talmont.id, quantity: "4" });
  for (const d of [dA, dB]) {
    await bookVia(d, cB.id, { type: "buy", date: "2026-06-01", security_id: lindqvist.id, quantity: "5", price: "20.00", gross_amount: "100.00" });
  }
  await must("PUT", `/securities/${talmont.id}/quotes`, { quotes: closes("2025-12-01", "2026-12-04", (i) => 45 + (i % 9)) });
  await must("PUT", `/securities/${lindqvist.id}/quotes`, { quotes: closes("2025-12-01", "2026-12-04", (i) => 19 + (i % 4)) });
  Object.assign(s, { cA: cA.id, cB: cB.id, cC: cC.id, dA: dA.id, dB: dB.id, dC: dC.id, talmont: talmont.id, lindqvist: lindqvist.id });

  // 2. One depot, two cash accounts: the same deposit and the same buy of 3
  //    Brennholt booked on each (an import made twice), then a 2:1 split.
  //    The depot sits in the bucket „Neuzugang“ that the view „Nur
  //    Neuzugang“ holds, the cash accounts in none: the buy crosses that
  //    view's boundary.
  const k1 = await ensureCash("UAT Konto Split 1", pid);
  const k2 = await ensureCash("UAT Konto Split 2", pid);
  const dS = await ensureDepot("UAT Depot Split", pid, k1.id);
  const buckets = await must("GET", "/buckets");
  const neu = byName(buckets, "Neuzugang");
  await must("PUT", `/securities_accounts/${dS.id}/buckets`, { bucket_ids: [neu.id] });
  const brennholt = await ensureSecurity("Brennholt Energie AG", "XS0000035037");
  for (const k of [k1, k2]) {
    await book({ type: "deposit", date: "2026-01-05", cash_account_id: k.id, gross_amount: "1000.00" });
    await bookVia(dS, k.id, { type: "buy", date: "2026-02-10", security_id: brennholt.id, quantity: "3", price: "50.00", gross_amount: "150.00" });
  }
  await must("POST", "/splits", { security_id: brennholt.id, date: "2026-04-01", ratio_numerator: 2, ratio_denominator: 1 });
  await must("PUT", `/securities/${brennholt.id}/quotes`, { quotes: closes("2025-12-01", "2026-12-04", (i) => (i < 17 ? 50 : 25) + (i % 3)) });
  const views = await must("GET", "/views");
  Object.assign(s, { k1: k1.id, k2: k2.id, dS: dS.id, brennholt: brennholt.id, neu_view: byName(views, "Nur Neuzugang").id });

  // 4. A security bought in one depot and delivered into another, priced.
  const k4 = await ensureCash("UAT Verrechnung Lieferung", pid);
  await book({ type: "deposit", date: "2026-01-02", cash_account_id: k4.id, gross_amount: "2000.00" });
  const d4a = await ensureDepot("UAT Depot Kauf", pid, k4.id);
  const d4b = await ensureDepot("UAT Depot Lieferung", pid, k4.id);
  const ostra = await ensureSecurity("Ostra Mühlenwerke AG", "XS0000035045");
  await book({ type: "buy", date: "2026-03-02", securities_account_id: d4a.id, cash_account_id: k4.id, security_id: ostra.id, quantity: "10", price: "100.00", gross_amount: "1000.00" });
  await book({ type: "inbound_delivery", date: "2026-05-04", securities_account_id: d4b.id, security_id: ostra.id, quantity: "10", price: "50.00" });
  await must("PUT", `/securities/${ostra.id}/quotes`, { quotes: closes("2025-12-01", "2026-12-04", (i) => 88 + ((i * 7) % 13)) });
  Object.assign(s, { k4: k4.id, d4a: d4a.id, d4b: d4b.id, ostra: ostra.id });

  // 5. A view of one cash account that opens on a deposit: nothing before it.
  const wb = byName(buckets, "UAT Wealth") || (await must("POST", "/buckets", { bucket: { name: "UAT Wealth" } }));
  const kw = await ensureCash("UAT Wealth Konto", pid);
  await must("PUT", `/cash_accounts/${kw.id}/buckets`, { bucket_ids: [wb.id] });
  await book({ type: "deposit", date: "2026-06-01", cash_account_id: kw.id, gross_amount: "10000.00" });
  await book({ type: "deposit", date: "2026-09-01", cash_account_id: kw.id, gross_amount: "500.00" });
  await book({ type: "removal", date: "2026-10-15", cash_account_id: kw.id, gross_amount: "200.00" });
  const wv = byName(views, "UAT Wealth") || (await must("POST", "/views", { view: { name: "UAT Wealth", include_all: false } }));
  await must("PUT", `/views/${wv.id}/buckets`, { include: [wb.id], exclude: [] });
  Object.assign(s, { kw: kw.id, wealth_view: wv.id });

  fs.writeFileSync(stateFile, JSON.stringify(s, null, 2));
  return s;
}

// The first slice's file: a deposit of 1.500.000,00 where 1.500,00 was meant.
const MISREAD_CSV = [
  "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle",
  "2025-01-02 00:00:00;Einlage;;;;1.500.000,00;;;1.500.000,00;Girokonto Beispielbank;;;",
  "2025-01-05 00:00:00;Einlage;;;;2.000,00;;;2.000,00;Girokonto Beispielbank;;;",
  "2025-01-14 10:00:00;Kauf;Nordwind Industrie AG;20;75,00;1.500,00;2,50;;1.502,50;Depot Beispiel;Girokonto Beispielbank;;",
  "2025-02-14 10:00:00;Kauf;Nordwind Industrie AG;10;80,00;800,00;2,50;;802,50;Depot Beispiel;Girokonto Beispielbank;;",
  "2025-03-01 00:00:00;Entnahme;;;;500,00;;;500,00;Girokonto Beispielbank;;;"
].join("\n") + "\n";

// ---------------------------------------------------------------- the browser

async function newPage(browser, viewport) {
  const ctx = await browser.newContext({
    viewport,
    deviceScaleFactor: 2,
    locale: "de-DE",
    colorScheme: "light",
    timezoneId: "UTC"
  });
  await ctx.addInitScript(() => {
    try { window.localStorage.setItem("portfolixir-theme", "light"); } catch (_) {}
  });
  const page = await ctx.newPage();
  page.on("pageerror", (e) => console.error("pageerror: " + e.message));
  return { ctx, page };
}

async function open(page, url) {
  await visit(page, base + url + (url.includes("?") ? "&" : "?") + "locale=de");
  await calm(page, url);
}

async function calm(page, what) {
  const state = await settle(page);
  if (!(state.connected && state.settled)) console.error("not settled: " + what + " " + JSON.stringify(state));
  await page.evaluate(() => document.fonts && document.fonts.ready);
}

const png = (name) => path.join(out, `${phase}-${name}.png`);

// Full page where no fixed bar is drawn at the bottom, otherwise screen by
// screen while scrolling (Sprint 34's walk).
async function shoot(page, name) {
  const fixedBottom = await page.evaluate(() => {
    const h = window.innerHeight;
    return [...document.querySelectorAll("body *")].some((el) => {
      const s = getComputedStyle(el);
      if (s.position !== "fixed" || s.display === "none" || s.visibility === "hidden") return false;
      const r = el.getBoundingClientRect();
      return r.width > 100 && r.height > 20 && r.bottom >= h - 2 && r.top > h / 2;
    });
  });
  if (!fixedBottom) {
    await page.screenshot({ path: png(name), fullPage: true });
    return [png(name)];
  }
  const total = await page.evaluate(() => document.documentElement.scrollHeight);
  const vh = page.viewportSize().height;
  const files = [];
  for (let y = 0, i = 1; ; i++) {
    await page.evaluate((top) => window.scrollTo(0, top), y);
    await page.waitForTimeout(250);
    const file = png(`${name}-${String(i).padStart(2, "0")}`);
    await page.screenshot({ path: file });
    files.push(file);
    if (y + vh >= total) break;
    y += vh - 200;
  }
  await page.evaluate(() => window.scrollTo(0, 0));
  return files;
}

// What the operator sees with `selector` scrolled into view (a dialog
// scrolls inside itself, so a full-page picture would not show it).
async function screen(page, selector, name) {
  const el = page.locator(selector).filter({ visible: true }).first();
  if (await el.count()) await el.scrollIntoViewIfNeeded();
  else console.error("not visible: " + selector);
  await page.waitForTimeout(300);
  await page.screenshot({ path: png(name) });
  return png(name);
}

const text = (page, selector) =>
  page.evaluate((sel) => [...document.querySelectorAll(sel)]
    .filter((e) => e.getClientRects().length > 0)
    .map((e) => e.innerText.replace(/\s+/g, " ").trim()), selector);

async function holdings(ids) {
  return (await must("GET", `/portfolios/1/holdings`))
    .filter((h) => ids.includes(h.security_id))
    .map((h) => ({ depot: h.securities_account_id, security: h.security_name, quantity: h.quantity, cost_basis: h.cost_basis, avg_cost: h.avg_cost }));
}

// ---------------------------------------------------------------- the steps

// Opens „Zusammenführen in …“ on a row and continues to step 2.
async function openMerge(page, kebab, targetId) {
  await open(page, "/portfolios");
  await page.click(kebab);
  await page.click("[data-role=menu-merge]");
  await page.waitForSelector("[data-role=merge-target]");
  await page.click(`label[data-role=merge-target][data-id='${targetId}']`);
  await calm(page, "pick target");
  await page.click("[data-role=merge-continue]");
  await page.waitForSelector("[data-role=merge-confirm]");
  await calm(page, "merge step 2");
}

async function chooseCollapse(page) {
  const choice = page.locator("[data-role=collapse-true]").first();
  if (await choice.count()) {
    await choice.click();
    await calm(page, "collapse choice");
  }
}

async function mergeStep(browser, s, r, cfg) {
  r.api_preview = (await api("GET", cfg.previewUrl)).json.data;
  r.holdings_before = await holdings(cfg.securities);
  for (const vp of [PHONE, DESK]) {
    const { ctx, page } = await newPage(browser, vp);
    await openMerge(page, cfg.kebab, cfg.target);
    await chooseCollapse(page);
    const w = vp.width;
    r[`dialog_${w}`] = {
      positions: await text(page, cfg.positionRows),
      flows: await text(page, "[data-role=merge-flows], [data-role=merge-flows-none]"),
      counts: await text(page, "[data-role=merge-counts]")
    };
    r[`pictures_${w}`] = [await screen(page, cfg.positionsAt, `${cfg.name}-${w}`)];
    if (cfg.flowsAt) r[`pictures_${w}`].push(await screen(page, cfg.flowsAt, `${cfg.name}-flows-${w}`));
    if (w === DESK.width && APPLY) {
      await page.click("[data-role=merge-confirm]");
      await page.waitForSelector("[data-role=merge-confirm]", { state: "detached", timeout: 30000 }).catch(() => {});
      await calm(page, "merge applied");
      r.applied_page = await text(page, "[role=status], .flash, [data-role=flash]");
      r.holdings_after = await holdings(cfg.securities);
    }
    await ctx.close();
  }
  save();
}

async function step1(browser, s) {
  results.steps["1"] = results.steps["1"] || {};
  await mergeStep(browser, s, results.steps["1"], {
    name: "1-depot-merge",
    previewUrl: `/securities_accounts/${s.dA}/merge_preview?target_id=${s.dB}`,
    kebab: `#account-kebab-${s.dA}`,
    target: s.dB,
    securities: [s.talmont, s.lindqvist],
    positionRows: "[data-role=merge-position] tr, [data-role=merge-position-line], [data-role=merge-other-depot], [data-role=merge-other-depot-line]",
    positionsAt: "[data-role=merge-position], [data-role=merge-position-line]"
  });
}

async function step2(browser, s) {
  results.steps["2"] = results.steps["2"] || {};
  await mergeStep(browser, s, results.steps["2"], {
    name: "2-cash-merge",
    previewUrl: `/cash_accounts/${s.k2}/merge_preview?target_id=${s.k1}`,
    kebab: `#cash-kebab-${s.k2}`,
    target: s.k1,
    securities: [s.brennholt],
    positionRows: "[data-role=merge-position] tr, [data-role=merge-position-line], [data-role=merge-pairs]",
    positionsAt: "[data-role=merge-pairs]",
    flowsAt: "[data-role=merge-flows], [data-role=merge-flows-none]"
  });
}

async function importPreview(page, csv) {
  await open(page, "/imports");
  await page.setInputFiles("input[type=file]", csv);
  await page.waitForSelector("text=Import bestätigen", { timeout: 60000 });
  await calm(page, "import preview");
  await page.evaluate(() => document.fonts && document.fonts.ready);
  return {
    table: await text(page, "table"),
    accounts: await text(page, "[data-role=cash-mapping-row], .import-mapping-row, [data-role=balance-move], [data-role=balance-why]"),
    main: (await page.evaluate(() => document.querySelector("main").innerText)).slice(0, 4000)
  };
}

async function discard(page) {
  await page.getByRole("button", { name: "Verwerfen" }).first().click();
  await calm(page, "discard");
}

async function step3(browser, s, csv) {
  const r = (results.steps["3"] = results.steps["3"] || {});
  // a) the file as it is, nothing stored under its names (once: b stores
  //    its cash account).
  const stored = byName(await must("GET", "/cash_accounts"), "Girokonto Beispielbank");
  for (const vp of stored ? [] : [DESK, PHONE]) {
    const { ctx, page } = await newPage(browser, vp);
    r[`fresh_${vp.width}`] = await importPreview(page, csv);
    r[`fresh_pictures_${vp.width}`] = await shoot(page, `3-import-${vp.width}`);
    await discard(page);
    await ctx.close();
  }
  // b) its cash account stored first, with a set balance dated after the
  //    two deposits and before the buys (a statement the operator set).
  let giro = byName(await must("GET", "/cash_accounts"), "Girokonto Beispielbank");
  if (!giro) {
    giro = await must("POST", "/cash_accounts", { cash_account: { name: "Girokonto Beispielbank", currency_code: "EUR", portfolio_id: s.portfolio_id } });
    await must("POST", `/cash_accounts/${giro.id}/balance`, { date: "2025-01-10", amount: "1000.00" });
  }
  r.giro_id = giro.id;
  for (const vp of [PHONE, DESK]) {
    const { ctx, page } = await newPage(browser, vp);
    r[`anchored_${vp.width}`] = await importPreview(page, csv);
    r[`anchored_pictures_${vp.width}`] = await shoot(page, `3-import-anchored-${vp.width}`);
    if (vp.width === DESK.width && APPLY) {
      r.balance_before = byName(await must("GET", "/cash_accounts"), "Girokonto Beispielbank").balance;
      await page.getByRole("button", { name: "Import bestätigen" }).first().click();
      await page.waitForTimeout(3000);
      await calm(page, "import confirmed");
      r.done = (await page.evaluate(() => document.querySelector("main").innerText)).slice(0, 1500);
      r.balance_after = byName(await must("GET", "/cash_accounts"), "Girokonto Beispielbank").balance;
    } else {
      await discard(page);
    }
    await ctx.close();
  }
  save();
}

// The chart's cost line, read back into a price through the quote line:
// each quote point's y against its close, a straight line fitted by least
// squares, the cost line's last y put through it.
// Ostra (a buy in one depot, a priced delivery into another) at both widths;
// Talmont (bought in C, transferred to A and back, after step 1's merge) at
// the desk.
async function step4(browser, s) {
  await chartStep(browser, s.ostra, "4", "4", [DESK, PHONE]);
  await chartStep(browser, s.talmont, "4_talmont", "4-talmont", [DESK]);
}

async function chartStep(browser, securityId, key, name, viewports) {
  const r = (results.steps[key] = results.steps[key] || {});
  const quotes = (await must("GET", `/securities/${securityId}/quotes?limit=1000`)).sort((a, b) => a.date.localeCompare(b.date));
  r.holdings_api = await holdings([securityId]);
  for (const vp of viewports) {
    const { ctx, page } = await newPage(browser, vp);
    await open(page, `/securities/${securityId}`);
    await page.click("#detail-tab-chart").catch(() => {});
    await calm(page, "chart tab");
    await page.locator("button.range-button", { hasText: /^\s*1J|1Y\s*$/ }).first().click().catch(() => {});
    await calm(page, "1Y");
    await page.click("#toggle-cost-basis");
    await calm(page, "cost line");
    const lines = await page.evaluate(() => {
      const pts = (cls) => [...document.querySelectorAll(`polyline.${cls}, .${cls} polyline, path.${cls}`)].map((p) =>
        (p.getAttribute("points") || "").trim().split(/\s+/).filter(Boolean).map((xy) => xy.split(",").map(Number)));
      return { quote: pts("quote-line"), cost: pts("chart-cost-basis") };
    });
    const q = lines.quote.flat();
    const inRange = quotes.slice(quotes.length - q.length);
    const n = q.length;
    const mx = inRange.reduce((a, x) => a + Number(x.close), 0) / n;
    const my = q.reduce((a, p) => a + p[1], 0) / n;
    let sxy = 0, sxx = 0;
    for (let i = 0; i < n; i++) { sxy += (Number(inRange[i].close) - mx) * (q[i][1] - my); sxx += (Number(inRange[i].close) - mx) ** 2; }
    const b = sxy / sxx, a = my - b * mx;
    const toPrice = (y) => (y - a) / b;
    const costPts = lines.cost.flat();
    r[`chart_${vp.width}`] = {
      quote_points: n,
      cost_stretches: lines.cost.map((l) => l.length),
      cost_first: costPts.length ? toPrice(costPts[0][1]).toFixed(2) : null,
      cost_last: costPts.length ? toPrice(costPts[costPts.length - 1][1]).toFixed(2) : null,
      cost_values: [...new Set(costPts.map((p) => toPrice(p[1]).toFixed(2)))],
      last_x_equals_quote: costPts.length ? costPts[costPts.length - 1][0] === q[n - 1][0] : null
    };
    r[`chart_pictures_${vp.width}`] = vp.width === DESK.width
      ? [await screen(page, "#detail-tab-panel-chart", `${name}-chart-${vp.width}`)]
      : [await screen(page, "#detail-tab-panel-chart svg", `${name}-chart-${vp.width}`)];
    await page.click("#detail-tab-holdings");
    await calm(page, "holdings tab");
    r[`holdings_tab_${vp.width}`] = await text(page, "#detail-tab-panel-holdings tr, #detail-tab-panel-holdings [data-role]");
    if (vp.width === DESK.width) r.holdings_picture = await screen(page, "#detail-tab-panel-holdings", `${name}-holdings-${vp.width}`);
    await ctx.close();
  }
  save();
}

async function step5(browser, s) {
  const r = (results.steps["5"] = results.steps["5"] || {});
  const q = `from=2026-06-01&to=2026-12-04`;
  r.api = (await api("GET", `/views/${s.wealth_view}/performance?${q}`)).json;
  for (const vp of [DESK, PHONE]) {
    const { ctx, page } = await newPage(browser, vp);
    await open(page, `/portfolio?view=${s.wealth_view}&${q}`);
    const summary = page.locator(".perf-table-disclosure summary").first();
    await summary.scrollIntoViewIfNeeded();
    await summary.click();
    await calm(page, "table open");
    r[`card_${vp.width}`] = await text(page, "#kpi-invested");
    r[`table_${vp.width}`] = await text(page, "[data-role=perf-summary-table] tr");
    r[`pictures_${vp.width}`] = [
      await screen(page, "#kpi-invested", `5-wealth-card-${vp.width}`),
      await screen(page, "[data-role=perf-summary-table]", `5-wealth-table-${vp.width}`)
    ];
    await ctx.close();
  }
  save();
}

module.exports = { api, must, setup };

if (require.main === module) {
  (async () => {
    const s = await setup();
    results.state = s;
    const browser = await chromium.launch();
    console.error("browser: " + browser.browserType().name() + " " + browser.version());
    let csv = csvArg;
    if (!csv) {
      csv = path.join(out, "misread.csv");
      fs.writeFileSync(csv, MISREAD_CSV);
    }
    if (STEPS.includes(1)) await step1(browser, s);
    if (STEPS.includes(2)) await step2(browser, s);
    if (STEPS.includes(3)) await step3(browser, s, csv);
    if (STEPS.includes(4)) await step4(browser, s);
    if (STEPS.includes(5)) await step5(browser, s);
    save();
    await browser.close();
  })().catch((e) => { console.error(e); save(); process.exit(1); });
}
