// The Sprint 37 UAT persona's walk: a German-speaking operator who keeps a
// plan per view and reads it on every surface (plan D-5).
//
//   UAT_TOKEN=<local token> node walk.js <base url> <before|after> <1200|393> <out dir> '<ids json>'
//
// <ids json> is what setup-trees.py printed. Run from test/browser, or with
// NODE_PATH set to its node_modules. The walk types into the editor as the
// operator does; the API is used to read, to order the trees (the Overview
// follows the first custom tree) and, with `reset`, to put the instance
// back so the walk can be run again at the other width.
"use strict";
const fs = require("fs");
const path = require("path");
const { settle, open, shot, text } = require("./lib.js");

const [base, phase, widthArg, out, idsJson, only] = process.argv.slice(2);
const width = Number(widthArg);
const ids = JSON.parse(idsJson);
const token = process.env.UAT_TOKEN;
const P = 1;      // the seed's first portfolio, "Demo Depot"
const VIEW = 1;   // the seed's view "Ohne Krypto"
const readings = {};

async function api(method, p, body) {
  const res = await fetch(`${base}/api/v1${p}`, {
    method,
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body)
  });
  const raw = await res.text();
  let json = null;
  try { json = JSON.parse(raw); } catch (_) {}
  return { status: res.status, json };
}

const viewQ = (view) => (view ? `&view=${view}` : "");

async function reset() {
  for (const tree of [ids.planprobe.id, ids.strategy.id, ids.aufplan.id]) {
    const plans = (await api("GET", `/portfolios/${P}/plans?classification_id=${tree}`)).json.data.plans;
    for (const plan of plans) await api("DELETE", `/plans/${plan.id}`);
  }
  await api("PUT", `/portfolios/${P}/cash_target?view=${VIEW}`, { cash_target_weight: null });
}

// The Overview's drift card follows the first custom tree; this puts one first.
async function firstTree(tree) {
  for (const t of [3, ids.planprobe.id, ids.strategy.id, ids.aufplan.id])
    await api("PATCH", `/classifications/${t}`, { classification: { position: t === tree ? 2 : 5 } });
}

async function apiRead(tree, view) {
  const a = (await api("GET", `/portfolios/${P}/allocation?classification_id=${tree}${viewQ(view)}`)).json.data;
  const pick = (r, keys) => Object.fromEntries(keys.map((k) => [k, r[k]]));
  const keys = ["name", "depth", "actual_weight", "target_weight", "target_source", "has_target",
    "drift_target_weight", "drift_weight", "drift_value", "child_target_sum"];
  const targets = (await api("GET", `/portfolios/${P}/targets?classification_id=${tree}${viewQ(view)}`)).json;
  const pos = (await api("GET", `/portfolios/${P}/position_targets?classification_id=${tree}${viewQ(view)}`)).json;
  const cash = (await api("GET", `/portfolios/${P}/cash_target?${view ? "view=" + view : ""}`)).json;
  const plans = (await api("GET", `/portfolios/${P}/plans?classification_id=${tree}`)).json.data.plans;
  return {
    total_value: a.total_value,
    top_level_target_sum: a.top_level_target_sum,
    unallocated_remainder: a.unallocated_remainder,
    deep_target_sum: a.deep_target_sum,
    drift_basis: a.drift_basis,
    categories: a.categories.map((r) => ({
      ...pick(r, keys),
      positions: (r.positions || []).map((p) => pick(p, ["security_name", "weight", "target_weight",
        "drift_target_weight", "drift_weight", "drift_value", "rebalance_quantity", "category_drift_share",
        "category_rebalance_quantity"]))
    })),
    cash: a.cash,
    unassigned: a.unassigned && pick(a.unassigned, ["market_value", "actual_weight"]),
    stored_targets: targets.data.targets,
    position_targets: pos.data,
    cash_target: cash.data.cash_target_weight,
    plans: plans.map((p) => pick(p, ["id", "name", "status", "view_id", "classification_id", "cash_target_weight"]))
  };
}

async function editorRead(page) {
  return {
    scope: await text(page, "[data-role=soll-editor-scope]"),
    rows: await page.$$eval("#soll-plan-form tbody tr:not([hidden])", (trs) => trs.map((tr) => {
      const input = tr.querySelector("input");
      const name = tr.querySelector("th").innerText.replace(/\s+/g, " ").trim();
      return name + " = " + (input ? `[${input.value}]` : tr.querySelector("td").innerText.trim());
    })),
    sum_parts: await text(page, "[data-role=soll-sum-parts]"),
    sum: await text(page, "[data-role=soll-sum]"),
    remainder: await text(page, "[data-role=soll-remainder]"),
    remainder_row: await text(page, ".soll-row--remainder"),
    cash_field: await page.$$eval("#soll-cash-target", (e) => e.map((i) => i.value)),
    cash_note: await text(page, "#soll-view-cash-note"),
    empty: await text(page, "[data-role=soll-empty]"),
    copy_preview: await text(page, "[data-role=soll-copy-preview]"),
    flash: await text(page, "[role=status], [role=alert]"),
    hints: await text(page, "#soll-editor .hint")
  };
}

async function gotoEditor(page, tree, view) {
  await page.goto(`${base}/classifications/${tree}?view=${view || "total"}`);
  await page.waitForSelector("#soll-editor");
  await settle(page);
}

async function wealthRead(page, tree, view) {
  await page.goto(`${base}/portfolio?tab=allocation&classification=${tree}&view=${view || "total"}`);
  await page.waitForSelector("[data-role=allocation-basis]");
  await settle(page);
  const disclosure = page.locator("#allocation-disclosure");
  if (!(await disclosure.evaluate((d) => d.open))) await disclosure.locator("summary").first().click();
  await settle(page);
  const toggle = page.locator("[data-role=toggle-all-categories]");
  if (await toggle.count()) {
    const label = (await toggle.innerText()).trim();
    if (/ausklappen|Expand/i.test(label)) { await toggle.click(); await settle(page); }
  }
  const t = (role) => text(page, `[data-role=${role}]`);
  return {
    url: page.url().replace(base, ""),
    active_view: await t("active-view"),
    basis: await t("allocation-basis"),
    target_sum: await t("target-sum-top-level"),
    drift_basis: await t("drift-basis"),
    notes: [...await t("no-plan-hint"), ...await t("no-plan-builtin"), ...await t("plan-overshoot-note"),
      ...await t("target-conflict-note")],
    head: await page.$$eval("#allocation-disclosure thead", (e) => e.map((x) => x.innerText.replace(/\s+/g, " ").trim())),
    rows: await page.$$eval("#allocation-disclosure tbody tr", (trs) => trs.filter((tr) => tr.offsetParent !== null)
      .map((tr) => tr.innerText.replace(/\s+/g, " ").trim())),
    hints: await t("rebalance-hint"),
    cash: await t("allocation-cash"),
    unassigned: await t("unassigned-hint"),
    centre: await t("sunburst-centre")
  };
}

async function overviewRead(page, view) {
  await page.goto(`${base}/dashboards/1?scope=${view || "total"}`);
  await page.waitForSelector("[data-role=dashboard-grid]");
  await settle(page);
  await page.waitForTimeout(1500);
  const t = (role) => text(page, `[data-role=${role}]`);
  return {
    scope: await t("dashboard-scope-name"),
    off_target: [...await t("off-target-count"), ...await t("off-target-beyond")],
    head: await page.$$eval("[data-role=allocation-drift-table] thead", (e) => e.map((x) => x.innerText.replace(/\s+/g, " ").trim())),
    rows: await t("allocation-drift-row"),
    note: await t("allocation-drift-note"),
    basis: await t("allocation-drift-basis")
  };
}

// The table with its categories folded, so the picture ends at the cash row.
async function fold(page) {
  const toggle = page.locator("[data-role=toggle-all-categories]");
  if ((await toggle.count()) && /einklappen|Collapse/i.test(await toggle.innerText())) { await toggle.click(); await settle(page); }
}
const widgetOf = (role) => `xpath=//*[@data-role="${role}"]/ancestor::*[contains(@class,"widget")][1]`;
const pic = (name) => path.join(out, phase, `${name}-${width}.png`);

async function typeInto(page, selector, value) {
  const field = page.locator(selector);
  await field.click();
  await field.press("Control+a");
  await field.press("Delete");
  if (value !== "") await page.keyboard.type(value);
  await page.waitForTimeout(250);
}

async function savePlan(page) {
  await page.getByRole("button", { name: "Plan speichern" }).click();
  await settle(page);
}

(async () => {
  fs.mkdirSync(path.join(out, phase), { recursive: true });
  if (only === "reset") { await reset(); await firstTree(3); return; }
  const { browser, page } = await open(width);
  const c1 = ids.planprobe.categories, c2 = ids.strategy.categories;
  const T1 = ids.planprobe.id, T2 = ids.strategy.id;
  await reset();

  // ---- Step 5 first, while the view has neither a plan nor a cash target:
  // a built-in tree chosen on Wealth, its hint, and where the hint leads.
  const builtin = async (label) => {
    const r = {};
    r.wealth = await wealthRead(page, 1, VIEW);
    const hint = page.locator("[data-role=no-plan-hint]");
    r.hint_html_links = await hint.locator("a").evaluateAll((as) => as.map((a) => a.innerText.trim() + " -> " + a.getAttribute("href")));
    await shot(page, "[data-role=no-plan-hint]", pic(`5-wealth-builtin-hint${label}`));
    if (r.hint_html_links.length) {
      await hint.locator("a").first().click();
      await settle(page);
    } else {
      await page.goto(`${base}/classifications/1?view=${VIEW}`);
      await settle(page);
    }
    r.landed = page.url().replace(base, "");
    r.tree_page_note = await text(page, "[data-role=builtin-plan-note]");
    r.tree_page_editor = await page.locator("#soll-editor").count();
    r.tree_page_buttons = await page.locator("#soll-editor button").allInnerTexts();
    r.tree_page_soll_text = await text(page, "#soll-editor");
    await shot(page, "#classifications-workspace", pic(`5-tree-page-builtin${label}`), { maxHeight: width < 600 ? 620 : 420 });
    await page.goto(`${base}/dashboards/3?scope=${VIEW}`);
    await settle(page); await page.waitForTimeout(1500);
    await page.selectOption("#dashboard-allocation-allocation-classification", "1");
    await settle(page); await page.waitForTimeout(1500);
    r.dashboard_hint = await text(page, "[data-role=no-plan-hint]");
    r.dashboard_hint_links = await page.locator("[data-role=no-plan-hint] a").evaluateAll((as) => as.map((a) => a.innerText.trim() + " -> " + a.getAttribute("href")));
    r.dashboard_basis = await text(page, "[data-role=allocation-basis]");
    await shot(page, "[data-role=no-plan-hint]", pic(`5-dashboard-builtin-hint${label}`));
    return r;
  };
  readings.s5_builtin_no_plan = await builtin("");

  // ---- Step 1: R-003's plan -------------------------------------------------
  await firstTree(T1);
  await gotoEditor(page, T1, VIEW);
  readings.s1_editor_empty = await editorRead(page);
  await page.getByRole("button", { name: "Plan anlegen" }).click();
  await page.waitForSelector("#soll-plan-form");
  await settle(page);
  await typeInto(page, `#soll-weight-${c1.Kern}`, "55");
  await typeInto(page, `#soll-weight-${c1.Wachstum}`, "25");
  await typeInto(page, `#soll-weight-${c1.Dividende}`, "15");
  await typeInto(page, `#soll-weight-${c1.Anleihen}`, "5");
  await page.keyboard.press("Tab");
  await settle(page);
  readings.s1_editor_typed = await editorRead(page);
  await savePlan(page);
  readings.s1_editor_saved = await editorRead(page);
  await shot(page, "#soll-editor", pic("1-editor-r003-plan"));
  await gotoEditor(page, T1, VIEW);
  readings.s1_editor_reloaded = await editorRead(page);
  readings.s1_api = await apiRead(T1, VIEW);
  readings.s1_wealth = await wealthRead(page, T1, VIEW);
  await fold(page);
  await shot(page, "#portfolio-allocation", pic("1-wealth-r003-plan"));
  readings.s1_overview = await overviewRead(page, VIEW);
  await shot(page, "#dashboard-allocation-drift", pic("1-overview-drift-r003-plan"));
  if (only === "1") { fs.writeFileSync(path.join(out, `readings-${phase}-${width}.json`), JSON.stringify(readings, null, 2)); await browser.close(); return; }


  // ---- Step 2: an explicit 0 % beside a blank (A3) -----------------------------
  await firstTree(T2);
  await gotoEditor(page, T2, VIEW);
  await page.getByRole("button", { name: "Plan anlegen" }).click();
  await page.waitForSelector("#soll-plan-form");
  await settle(page);
  await typeInto(page, `#soll-weight-${c2.Core}`, "50");
  await typeInto(page, `#soll-weight-${c2.Satellite}`, "50");
  await typeInto(page, `#soll-weight-${c2.Legacy}`, "0");
  await page.keyboard.press("Enter");          // the operator saves with Enter
  await settle(page);
  readings.s2_editor_saved = await editorRead(page);
  await shot(page, "#soll-editor", pic("2-editor-zero-and-blank"));
  readings.s2_api = await apiRead(T2, VIEW);
  readings.s2_wealth = await wealthRead(page, T2, VIEW);
  await shot(page, "#allocation-disclosure", pic("2-wealth-zero-and-blank"), { maxHeight: width < 600 ? 1010 : 1010 });
  readings.s2_overview = await overviewRead(page, VIEW);
  await shot(page, "#dashboard-allocation-drift", pic("2-overview-drift-zero-and-blank"));
  await shot(page, "#dashboard-attention", pic("2-overview-off-target-card"));

  // ---- Step 3: the view's cash target, then „Plan löschen“ ----------------------
  await firstTree(T1);
  await gotoEditor(page, T1, VIEW);
  await typeInto(page, "#soll-cash-target", "5");
  if (phase === "after") {
    await page.getByRole("button", { name: "Cash-Ziel speichern" }).click();
    await settle(page);
    readings.s3_editor_cash_saved = await editorRead(page);
    await shot(page, "#soll-editor", pic("3-editor-cash-row-105"));
  } else {
    await page.keyboard.press("Tab");
    await settle(page);
    readings.s3_editor_cash_typed = await editorRead(page);
  }
  // 105 % is too much: the operator makes room in Kern.
  await typeInto(page, `#soll-weight-${c1.Kern}`, "50");
  await page.keyboard.press("Tab");
  await settle(page);
  await savePlan(page);
  readings.s3_editor_plan_saved = await editorRead(page);
  await shot(page, "#soll-editor", pic("3-editor-cash-target-with-plan"));
  readings.s3_api_plan = await apiRead(T1, VIEW);
  readings.s3_wealth_plan = await wealthRead(page, T1, VIEW);
  await fold(page);
  await shot(page, "#allocation-disclosure", pic("3-wealth-cash-row-with-plan"));
  readings.s3_overview_plan = await overviewRead(page, VIEW);
  await shot(page, "#dashboard-allocation-drift", pic("3-overview-cash-row-with-plan"));
  // a tree of the same view without a plan: the built-in asset classes
  readings.s3_api_noplan_tree = await apiRead(1, VIEW);
  readings.s3_wealth_noplan_tree = await wealthRead(page, 1, VIEW);
  await fold(page);
  await shot(page, "#portfolio-allocation", pic("3-wealth-cash-row-tree-without-plan"));
  // „Plan löschen“
  await gotoEditor(page, T1, VIEW);
  const before = page.dialogs.length;
  await page.getByRole("button", { name: "Plan löschen" }).click();
  await settle(page);
  readings.s3_delete_confirm = page.dialogs.slice(before);
  readings.s3_editor_deleted = await editorRead(page);
  await shot(page, "#soll-editor", pic("3-editor-after-plan-loeschen"));
  readings.s3_api_deleted = await apiRead(T1, VIEW);
  readings.s3_wealth_deleted = await wealthRead(page, T1, VIEW);
  await fold(page);
  await shot(page, "#portfolio-allocation", pic("3-wealth-after-plan-loeschen"));
  readings.s3_overview_deleted = await overviewRead(page, VIEW);
  await shot(page, "#dashboard-allocation-drift", pic("3-overview-after-plan-loeschen"));

  // ---- Step 4: blank a weight, save twice, copy over a plan ---------------------
  await firstTree(T2);
  await gotoEditor(page, T2, VIEW);
  readings.s4_editor_before_blank = await editorRead(page);
  await typeInto(page, `#soll-weight-${c2.Legacy}`, "");
  await page.keyboard.press("Tab");
  await settle(page);
  await savePlan(page);
  readings.s4_editor_blank_saved = await editorRead(page);
  await gotoEditor(page, T2, VIEW);
  readings.s4_editor_blank_reloaded = await editorRead(page);
  readings.s4_api_blank = await apiRead(T2, VIEW);
  await savePlan(page);
  readings.s4_editor_no_change = await editorRead(page);
  readings.s4_focus_after_no_change = await page.evaluate(() => document.activeElement && (document.activeElement.id || document.activeElement.tagName));
  await shot(page, "#soll-editor", pic("4-editor-save-without-change"));
  // a second plan on the same tree, in the scope „Alles“ (its cash target is the seed's 20 %)
  await gotoEditor(page, T2, null);
  await page.getByRole("button", { name: "Plan anlegen" }).click();
  await page.waitForSelector("#soll-plan-form");
  await settle(page);
  await typeInto(page, `#soll-weight-${c2.Core}`, "40");
  await typeInto(page, `#soll-weight-${c2.Loose}`, "10");
  await page.keyboard.press("Tab");
  await settle(page);
  await savePlan(page);
  readings.s4_editor_source = await editorRead(page);
  // back in the view: copy the other plan over this one
  await gotoEditor(page, T2, VIEW);
  readings.s4_copy_options = await page.locator("#soll-copy-from option").allInnerTexts();
  await page.selectOption("#soll-copy-from", { index: 1 });
  await settle(page);
  readings.s4_editor_copy_preview = await editorRead(page);
  await shot(page, "#soll-editor", pic("4-editor-copy-preview"));
  await savePlan(page);
  readings.s4_editor_copy_saved = await editorRead(page);
  await gotoEditor(page, T2, VIEW);
  readings.s4_editor_copy_reloaded = await editorRead(page);
  await shot(page, "#soll-editor", pic("4-editor-copy-result"));
  readings.s4_api_copy = await apiRead(T2, VIEW);
  readings.s4_wealth_copy = await wealthRead(page, T2, VIEW);

  // ---- Step 1b: a view held exactly on its plan (the amendment's examples 1 and 2):
  // a blank parent over two targeted children, and a cash target. The operator
  // types what the view holds, to four places.
  const T3 = ids.aufplan.id, c3 = ids.aufplan.categories;
  await firstTree(T3);
  const held = await apiRead(T3, VIEW);
  const pct = (w) => (Math.round(Number(w) * 1e6) / 1e4).toFixed(4);
  const w = Object.fromEntries(held.categories.map((c) => [c.name, pct(c.actual_weight)]));
  const cashPct = (100 - Number(w.Kern) - Number(w.Wachstum) - Number(w.Dividende)).toFixed(4);
  readings.s1b_typed = { Kern: w.Kern, Wachstum: w.Wachstum, Dividende: w.Dividende, cash: cashPct };
  await gotoEditor(page, T3, VIEW);
  await page.getByRole("button", { name: "Plan anlegen" }).click();
  await page.waitForSelector("#soll-plan-form");
  await settle(page);
  // The test browser's number fields take a point; a German browser takes the comma.
  const comma = (s) => s;
  await typeInto(page, `#soll-weight-${c3.Kern}`, comma(w.Kern));
  await typeInto(page, `#soll-weight-${c3.Wachstum}`, comma(w.Wachstum));
  await typeInto(page, `#soll-weight-${c3.Dividende}`, comma(w.Dividende));
  await typeInto(page, "#soll-cash-target", comma(cashPct));
  if (phase === "after") {
    await page.getByRole("button", { name: "Cash-Ziel speichern" }).click();
    await settle(page);
  }
  await savePlan(page);
  readings.s1b_editor = await editorRead(page);
  await shot(page, "#soll-editor", pic("1b-editor-held-on-plan"));
  readings.s1b_api = await apiRead(T3, VIEW);
  readings.s1b_wealth = await wealthRead(page, T3, VIEW);
  await fold(page);
  await shot(page, "#portfolio-allocation", pic("1b-wealth-held-on-plan"));
  readings.s1b_overview = await overviewRead(page, VIEW);
  await shot(page, "#dashboard-allocation-drift", pic("1b-overview-held-on-plan"));
  await shot(page, "#dashboard-attention", pic("1b-overview-off-target-card"));

  readings.dialogs = page.dialogs;
  fs.writeFileSync(path.join(out, `readings-${phase}-${width}.json`), JSON.stringify(readings, null, 2));
  await browser.close();
})().catch((error) => {
  try { fs.writeFileSync(path.join(out, `readings-${phase}-${width}.partial.json`), JSON.stringify(readings, null, 2)); } catch (_) {}
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(1);
});
