// Sprint 34 UAT walk (plan D-5): the persona's pictures and measurements,
// against a running server on the review seed (priv/demo/README.md).
//
//   node uat.js <base_url> <before|after> <out_dir>
//   (STEPS=1,2,3 picks the steps; STARTER/RENAMED name step 2's starter;
//   OVERVIEW_URL=/dashboards/N PULLBACKS_URL=/dashboards/M reuse copies made earlier)
//
// Steps: 1 a fresh „Überblick“ from the gallery, 2 rename/delete of a
// starter (on `main` only the edit bar is pictured), 3 „Rücksetzer“ from
// the gallery. Four windows, German, light theme, device scale 2. Phone and
// any window with a fixed bottom navigation are pictured screen by screen
// while scrolling, never as one full-page capture.
"use strict";

const fs = require("fs");
const path = require("path");
// The repository's browser helpers and its Playwright (npm ci --prefix test/browser).
const TB = path.resolve(__dirname, "../../../test/browser") + "/";
const { chromium } = require(TB + "node_modules/playwright");
const { settle, visit } = require(TB + "settle");

const [base, phase, out] = process.argv.slice(2);
if (!base || !phase || !out) {
  console.error("usage: node uat.js <base_url> <before|after> <out_dir>");
  process.exit(2);
}
fs.mkdirSync(out, { recursive: true });

const WIDTHS = [
  { width: 1200, height: 900 },
  { width: 834, height: 1112 },
  { width: 760, height: 580 },
  { width: 393, height: 852 }
];

const results = { phase, base, steps: {} };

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
  const state = await settle(page);
  if (!(state.connected && state.settled)) console.error("not settled: " + url + " " + JSON.stringify(state));
  await page.evaluate(() => document.fonts && document.fonts.ready);
}

// Screenshots: full page where no fixed bar is drawn at the bottom,
// otherwise viewport by viewport while scrolling.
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
    const file = path.join(out, name + ".png");
    await page.screenshot({ path: file, fullPage: true });
    return [file];
  }
  const total = await page.evaluate(() => document.documentElement.scrollHeight);
  // The sticky top bar covers the top of each screen: step by what is
  // visible under it, less a strip of overlap.
  const covered = await page.evaluate(() => {
    let bottom = 0;
    for (const el of document.querySelectorAll("body *")) {
      const s = getComputedStyle(el);
      if (!["sticky", "fixed"].includes(s.position) || s.display === "none") continue;
      const r = el.getBoundingClientRect();
      if (r.top <= 1 && r.width > 200 && r.height < window.innerHeight / 3) bottom = Math.max(bottom, r.bottom);
    }
    return Math.ceil(bottom);
  });
  const vh = page.viewportSize().height;
  const files = [];
  let y = 0;
  let i = 1;
  while (true) {
    await page.evaluate((top) => window.scrollTo(0, top), y);
    await page.waitForTimeout(250);
    const file = path.join(out, `${name}-${String(i).padStart(2, "0")}.png`);
    await page.screenshot({ path: file });
    files.push(file);
    if (y + vh >= total) break;
    y += vh - covered - 120; // overlap: no line falls between two screens or under the top bar
    i += 1;
  }
  await page.evaluate(() => window.scrollTo(0, 0));
  return files;
}

// Reads every tile in its visible form: the tops of title, figure and line,
// the footer, S content, and anything cut or ending in „…“.
async function measure(page) {
  return page.evaluate(() => {
    const visible = (el) => {
      if (!el) return false;
      const s = getComputedStyle(el);
      if (s.display === "none" || s.visibility === "hidden") return false;
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    };
    const top = (el) => (visible(el) ? Math.round(el.getBoundingClientRect().top + window.scrollY) : null);
    const pick = (tile, selectors) => {
      for (const sel of selectors) {
        const found = [...tile.querySelectorAll(sel)].find(visible);
        if (found) return found;
      }
      return null;
    };
    const tiles = [...document.querySelectorAll(".dashboard-widget")].filter(visible);
    return tiles.map((tile) => {
      const r = tile.getBoundingClientRect();
      const title = tile.querySelector(".widget__head h2");
      const form = [...tile.querySelectorAll("[data-form]")].find(visible) || tile;
      const figure = pick(form, ["[data-slot='figure']", ".widget-figure__value", "[data-anatomy='figure']", ".widget-total__figure"]);
      const line = pick(form, ["[data-slot='line']", ".widget-figure__sub", ".widget-total__sub"]);
      const footer = pick(tile, ["[data-slot='footer']", "footer.widget__foot"]);
      const links = [...tile.querySelectorAll("a[href]")].filter(visible).map((a) => a.textContent.trim().replace(/\s+/g, " "));
      const lists = [...form.querySelectorAll("ul, ol, table")].filter(visible)
        .map((l) => l.tagName.toLowerCase() + "." + (l.className || "").toString().split(" ")[0] + "(" + l.querySelectorAll("li, tbody tr").length + ")");
      const isName = (el) => !!el.closest("[data-slot='name'], [class*='name'], [class*='security'], h2");
      const cut = [];
      const hidden = (el) => !!el.closest(".visually-hidden, .sr-only, caption, [hidden]");
      const scan = [...form.querySelectorAll("*"), ...tile.querySelectorAll("footer *, .widget__foot")];
      for (const el of scan) {
        if (!visible(el) || hidden(el)) continue;
        const br = el.getBoundingClientRect();
        if (br.width <= 2 || br.height <= 2) continue;
        const own = [...el.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join("").trim();
        const s = getComputedStyle(el);
        const text = el.textContent.trim().replace(/\s+/g, " ").slice(0, 80);
        if (own.endsWith("…")) cut.push({ how: "ends in …", text, name: isName(el) });
        const clipsX = s.overflowX !== "visible" && el.scrollWidth > el.clientWidth + 1;
        const clipsY = s.overflowY !== "visible" && el.scrollHeight > el.clientHeight + 1 && !["auto", "scroll"].includes(s.overflowY);
        if (text && clipsX && !["auto", "scroll"].includes(s.overflowX)) cut.push({ how: s.textOverflow === "ellipsis" ? "ellipsis" : "clipped x", text, name: isName(el) });
        if (text && clipsY) cut.push({ how: s.webkitLineClamp && s.webkitLineClamp !== "none" ? "line-clamp" : "clipped y", text, name: isName(el) });
        const er = el.getBoundingClientRect();
        if (own && er.bottom > r.bottom + 1) cut.push({ how: "below tile", text, name: isName(el) });
      }
      if (title && title.scrollWidth > title.clientWidth + 1) cut.push({ how: "title ellipsis", text: title.textContent.trim(), name: true });
      return {
        kind: tile.dataset.widgetKind,
        size: tile.dataset.size,
        form: form.dataset ? form.dataset.form || "-" : "-",
        box: { top: Math.round(r.top + window.scrollY), bottom: Math.round(r.bottom + window.scrollY), left: Math.round(r.left), width: Math.round(r.width) },
        title: title ? title.textContent.trim() : null,
        titleTop: top(title),
        figure: figure ? figure.textContent.trim().replace(/\s+/g, " ").slice(0, 40) : null,
        figureTop: top(figure),
        line: line ? line.textContent.trim().replace(/\s+/g, " ").slice(0, 60) : null,
        lineTop: top(line),
        footerTop: top(footer),
        links,
        lists,
        cut
      };
    });
  });
}

// Groups tiles by the row they start on (same top) and end on (same
// bottom), and reports the spread of each line within a group.
function rows(tiles) {
  const by = (key) => {
    const groups = {};
    for (const t of tiles) (groups[t.box[key]] = groups[t.box[key]] || []).push(t);
    return Object.values(groups).filter((g) => g.length > 1);
  };
  const spread = (g, k) => {
    const v = g.map((t) => t[k]).filter((x) => x !== null);
    return v.length > 1 ? Math.max(...v) - Math.min(...v) : null;
  };
  return {
    starts: by("top").map((g) => ({
      tiles: g.map((t) => `${t.kind}/${t.size}`),
      title: spread(g, "titleTop"),
      figure: spread(g, "figureTop"),
      line: spread(g, "lineTop"),
      tops: g.map((t) => [t.titleTop, t.figureTop, t.lineTop])
    })),
    ends: by("bottom").map((g) => ({
      tiles: g.map((t) => `${t.kind}/${t.size}`),
      footer: spread(g, "footerTop"),
      footers: g.map((t) => t.footerTop)
    }))
  };
}

async function fromGallery(browser, key) {
  const { ctx, page } = await newPage(browser, WIDTHS[0]);
  await open(page, "/dashboards/new");
  await page.click(`[data-template='${key}']`);
  await page.waitForFunction(() => document.getElementById("new-dashboard-dialog")?.open);
  const name = await page.inputValue("#new-dashboard-form input[name='dashboard[name]']");
  await Promise.all([
    page.waitForURL((u) => /\/dashboards\/\d+/.test(u.pathname), { timeout: 15000 }),
    page.click("#new-dashboard-form button[type='submit']")
  ]);
  const url = new URL(page.url()).pathname;
  await ctx.close();
  return { name, url };
}

async function walkBoard(browser, step, what, url) {
  results.steps[step + "-" + what] = {};
  for (const viewport of WIDTHS) {
    const { ctx, page } = await newPage(browser, viewport);
    await open(page, url);
    const tiles = await measure(page);
    const files = await shoot(page, `${phase}-${step}-${what}-${viewport.width}`);
    results.steps[step + "-" + what][viewport.width] = { url, files: files.map((f) => path.basename(f)), rows: rows(tiles), tiles };
    await ctx.close();
  }
}

async function editBar(browser) {
  results.steps["2-edit"] = {};
  for (const viewport of WIDTHS) {
    const { ctx, page } = await newPage(browser, viewport);
    await open(page, "/dashboards/1");
    await page.click("[data-role='edit-start']");
    await page.waitForSelector("[data-role='edit-done']");
    await page.waitForTimeout(400);
    const bar = await page.evaluate(() => {
      const bar = document.querySelector(".dashboard-edit-actions");
      return {
        buttons: [...bar.querySelectorAll("button")].map((b) => b.textContent.trim().replace(/\s+/g, " ")),
        nameField: !!document.querySelector(".dashboard-edit-actions input, [data-role='edit-name']"),
        deleteButton: [...document.querySelectorAll("button")].some((b) => /löschen/i.test(b.textContent) && /Dashboard/.test(b.textContent))
      };
    });
    const file = path.join(out, `${phase}-2-edit-bar-${viewport.width}.png`);
    await page.screenshot({ path: file });
    results.steps["2-edit"][viewport.width] = { bar, files: [path.basename(file)] };
    // Leave without saving.
    await page.click("[data-role='edit-reset']").catch(() => {});
    await ctx.close();
  }
}

// Step 2 on the sprint: the name field, two refused names, a rename stored
// with „Fertig“, the delete dialog cancelled, then the delete, the page it
// opens and a reload. STARTER names the starter (default „Risiko“).
async function dashboardHref(page, name) {
  return page.evaluate((name) => {
    const a = [...document.querySelectorAll("a[href^='/dashboards/']")].find((a) => a.textContent.trim() === name);
    return a ? a.getAttribute("href") : null;
  }, name);
}

async function barRects(page) {
  return page.evaluate(() =>
    [...document.querySelectorAll(".dashboard-edit-actions button")].filter((b) => b.offsetParent).map((b) => {
      const r = b.getBoundingClientRect();
      return b.textContent.trim().replace(/\s+/g, " ") + "@" + Math.round(r.left) + "," + Math.round(r.top);
    })
  );
}

async function nameState(page) {
  return page.evaluate(() => {
    const input = document.getElementById("dashboard-edit-name");
    const error = document.getElementById("dashboard-edit-name-error");
    const ir = input && input.getBoundingClientRect();
    const er = error && error.getBoundingClientRect();
    return {
      value: input && input.value,
      invalid: input && input.getAttribute("aria-invalid"),
      error: error && error.textContent.trim(),
      errorBelowField: !!(ir && er && er.top >= ir.bottom - 1 && Math.abs(er.left - ir.left) < 40),
      status: (document.getElementById("dashboard-edit-status") || {}).textContent
    };
  });
}

async function shotTop(page, name) {
  const file = path.join(out, `${phase}-${name}.png`);
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({ path: file });
  return path.basename(file);
}

async function startEdit(page, href) {
  await open(page, href);
  await page.click("[data-role='edit-start']");
  await page.waitForSelector("#dashboard-edit-name");
  await page.waitForTimeout(300);
}

async function typeName(page, value) {
  await page.fill("#dashboard-edit-name", value);
  await page.dispatchEvent("#dashboard-edit-name", "input");
  await page.waitForTimeout(600);
  await settle(page);
}

async function manage(browser) {
  const starter = process.env.STARTER || "Risiko";
  const renamed = process.env.RENAMED || "Risiko und Crashes";
  const r = (results.steps["2-manage"] = { starter, renamed });
  let href;
  // The field and the two refusals at every width; nothing stored.
  for (const viewport of WIDTHS) {
    const w = viewport.width;
    const { ctx, page } = await newPage(browser, viewport);
    await open(page, "/dashboards/1");
    href = href || (await dashboardHref(page, starter));
    await startEdit(page, href);
    const at = (r[w] = { files: [] });
    at.bar = await barRects(page);
    at.field = await nameState(page);
    at.files.push(await shotTop(page, `2-edit-bar-${w}`));
    // Each refused name is sent with „Fertig“: the error stands under the
    // field, the buttons stay where they were, nothing is stored.
    for (const [label, value] of [["empty", ""], ["61", "x".repeat(61)]]) {
      await typeName(page, value);
      await page.click("#dashboard-edit-done");
      await page.waitForTimeout(800);
      await settle(page);
      at["refused-" + label] = { state: await nameState(page), bar: await barRects(page) };
      at.files.push(await shotTop(page, `2-name-${label}-${w}`));
    }
    await page.click("[data-role='edit-reset']").catch(() => {});
    await page.waitForTimeout(400);
    await ctx.close();
  }
  // The rename, stored with „Fertig“ (1200), seen after a reload.
  {
    const { ctx, page } = await newPage(browser, WIDTHS[0]);
    await startEdit(page, href);
    await typeName(page, renamed);
    await page.click("#dashboard-edit-done");
    await page.waitForTimeout(1000);
    await settle(page);
    r.renameStatus = await page.evaluate(() => (document.getElementById("dashboard-edit-status") || {}).textContent);
    await open(page, href);
    r.renameAfterReload = {
      topbar: await page.evaluate(() => (document.getElementById("app-topbar-title") || {}).textContent.trim().replace(/\s+/g, " ")),
      menu: await dashboardHref(page, renamed)
    };
    r.renameFiles = [await shotTop(page, "2-renamed-1200")];
    await ctx.close();
  }
  // The delete dialog: opened and cancelled at every width; the delete at 393.
  for (const viewport of WIDTHS) {
    const w = viewport.width;
    const { ctx, page } = await newPage(browser, viewport);
    await startEdit(page, href);
    await page.click("#dashboard-delete");
    await page.waitForFunction(() => document.getElementById("delete-preview-dialog")?.open, null, { timeout: 10000 });
    await page.waitForTimeout(400);
    r[w].dialog = await page.evaluate(() => document.getElementById("delete-preview-dialog").innerText.replace(/\n+/g, " | "));
    r[w].files.push(await shotTop(page, `2-delete-dialog-${w}`));
    await page.click("#delete-preview-dialog [data-role='delete-preview-cancel']");
    await page.waitForTimeout(500);
    r[w].afterCancel = await page.evaluate(() => ({
      dialogOpen: !!document.getElementById("delete-preview-dialog")?.open,
      focus: document.activeElement && (document.activeElement.id || document.activeElement.textContent.trim())
    }));
    if (w === 393) {
      await page.click("#dashboard-delete");
      await page.waitForFunction(() => document.getElementById("delete-preview-dialog")?.open);
      await page.waitForTimeout(300);
      await Promise.all([
        page.waitForURL((u) => u.pathname !== href, { timeout: 15000 }).catch(() => {}),
        page.click("#delete-preview-confirm")
      ]);
      await settle(page);
      await page.waitForTimeout(500);
      r.deleted = {
        url: new URL(page.url()).pathname,
        status: await page.evaluate(() =>
          [...document.querySelectorAll("[role='status'], [role='alert'], #dashboard-edit-status, .flash")]
            .map((e) => e.textContent.trim().replace(/\s+/g, " ")).filter(Boolean))
      };
      r.deletedFiles = [await shotTop(page, "2-deleted-393")];
      await open(page, "/dashboards/1");
      await page.click(".app-topbar__title button, #app-topbar-title, [aria-haspopup]").catch(() => {});
      await page.waitForTimeout(400);
      r.deletedFiles.push(await shotTop(page, "2-reload-menu-393"));
      await open(page, href);
      r.deletedVisit = { url: new URL(page.url()).pathname, text: await page.evaluate(() => document.querySelector("main") ? document.querySelector("main").innerText.slice(0, 200) : "") };
      r.deletedFiles.push(await shotTop(page, "2-deleted-url-393"));
    }
    await ctx.close();
  }
  {
    const { ctx, page } = await newPage(browser, WIDTHS[0]);
    await open(page, "/dashboards/1");
    r.reloadMenu1200 = await page.evaluate(() =>
      [...document.querySelectorAll(".app-sidebar a[href^='/dashboards/'], nav a[href^='/dashboards/']")].map((a) => a.textContent.trim()));
    r.reloadFiles = [await shotTop(page, "2-reload-1200")];
    await ctx.close();
  }
}

(async () => {
  const browser = await chromium.launch({ headless: true, channel: "chromium-headless-shell" });
  try {
    const steps = (process.env.STEPS || "1,2,3").split(",");
    if (steps.includes("2") && phase !== "before") await manage(browser);
    // The gallery itself, once per width.
    results.steps["1-gallery"] = {};
    if (steps.includes("1")) for (const viewport of WIDTHS) {
      const { ctx, page } = await newPage(browser, viewport);
      await open(page, "/dashboards/new");
      const files = await shoot(page, `${phase}-1-gallery-${viewport.width}`);
      results.steps["1-gallery"][viewport.width] = { files: files.map((f) => path.basename(f)) };
      await ctx.close();
    }
    if (!steps.includes("1") && !steps.includes("3")) return;
    const overview = process.env.OVERVIEW_URL ? { name: "(reused)", url: process.env.OVERVIEW_URL } : await fromGallery(browser, "overview");
    results.created = { overview };
    await walkBoard(browser, "1", "ueberblick", overview.url);
    if (phase === "before" && steps.includes("2")) await editBar(browser);
    const pullbacks = process.env.PULLBACKS_URL ? { name: "(reused)", url: process.env.PULLBACKS_URL } : await fromGallery(browser, "pullbacks");
    results.created.pullbacks = pullbacks;
    await walkBoard(browser, "3", "ruecksetzer", pullbacks.url);
  } finally {
    await browser.close();
    fs.writeFileSync(path.join(out, `${phase}-measurements${process.env.STEPS ? "-" + process.env.STEPS.replace(/,/g, "") : ""}.json`), JSON.stringify(results, null, 2));
  }
})().catch((e) => {
  console.error(e.stack);
  process.exit(1);
});
