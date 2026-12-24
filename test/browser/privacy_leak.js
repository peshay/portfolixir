// The privacy mode's leak test (Sprint 26 P3, I22, FR-51; plan D-1 exit
// criterion 3): with the mode switched on through its own switch, every page
// of the shell — each live route the router lists, each area tab it links,
// each detail tab it offers and each view it links in place (Cash flow's
// facets, "After the sale"'s comparison modes, any link naming a tab) — is
// read in both themes at 1200 and 390 px, and the walk fails on any
// figure in a currency or quantity it finds: in the visible text, in the
// live document (attributes, hidden text, a chart's JSON payload) and in
// the page source the server sent. It fails as well on any step that did
// not render: an error status, a crashed LiveView, a click that did not
// arrive (fix round of the Sprint 26 closing act), and on a page whose
// loads have not landed after 45 s: each step is read once nothing on the
// page is busy (`settle`; the Sprint 28 closing act). After the pages it opens
// the declared open states — a dialog, a drawer, a flow's preview — each by
// its own clicks, and reads each the same way, an enabled form control's
// value excepted where the state is a form that edits a stored figure
// (DESIGN.md → Privacy mode, "Forms keep their values"; the privacy lens of
// the closing act).
// Each width is walked once, and every view on it is read in each theme in
// turn, the theme set as the page sets it (`data-theme` on the root, which
// only the stylesheet reads): the server sends the same markup in either
// theme, so a walk per theme opened and settled every view twice to read
// it. The waits for a view's loads were four fifths of the walk, and the
// walk half of the browser job (Sprint 39 M2: 1,095 s before, 687 s after,
// on one machine, with the same 1,332 reads and the same leaks named).
// Driven by test/browser/privacy_leak_test.exs, which boots the endpoint on
// the review seed and passes its base URL and a JSON file of the pages to
// walk.
//
// Prints one JSON object on stdout: {"ok": true, "visited": n} or
// {"ok": false, "error": "...", "findings": [...]}; the exit status is 0
// either way unless the browser itself fails.
"use strict";

const fs = require("fs");
const { launchChromium } = require("./launch");
const { settle, visit, draw, follow, leave } = require("./settle");

const WIDTHS = [
  { width: 1200, height: 900 },
  { width: 390, height: 844 }
];
const THEMES = ["light", "dark"];
// What a step that is not a theme's read names as its themes: it ran once
// for both.
const BOTH = THEMES.join("+");

// Shows the open page in `theme`, as the page's own switch does
// (`data-theme` on the root; theme-boot.js, the root layout's control).
function showTheme(page, theme) {
  return page.evaluate((th) => {
    document.documentElement.dataset.theme = th;
  }, theme);
}

// Runs in the page: every figure in a currency or quantity it can find.
// The pages render in German (`locale: de-DE`), so an amount is digits with
// a decimal comma, thousands grouped by dots: "88.307,02", "-19,50", "0,00";
// one written without its dots ("4250,00", a form's example) is one too.
// What stays in the mode is told apart by what follows or precedes it: a
// percentage ("9,0 %", "+9,0%"), percentage points ("1,2 pp"), a ratio
// ("×1,09"), and the first two items of a JSON array of whole numbers
// ("[36,37]", a stored record's ids in the journal's stored values: a
// comma there separates items and is no decimal comma; the walk flagged it
// only while the ids had at most three digits). The other figures that stay (a correlation, a rate, a
// risk-adjusted return) sit in the elements `plainSelectors` lists, each
// with the reason it stays. A quantity is also any number its unit names,
// a whole one included: "30 Stück", "12 shares".
// In a table cell a raw decimal as stored is an amount too ("123.45",
// "1234.5": the journal's stored values; closing act of Sprint 26, finding
// S2): a point and one to four digits, not part of a word, a time, a German
// date ("06.11.2026", "06.11."), a version ("0.1.14") or a German amount;
// three digits after at most three are a German thousands group ("1.250")
// and a month and a year a German month ("11.2025"), neither a decimal.
function scan(args) {
  const AMOUNT = /(^|[^\d.,])([+\-−]?(?:\d{1,3}(?:\.\d{3})+|\d+),\d+)(?![\d,])/g;
  const QUANTITY = /(^|[^\d.,])(\d[\d.,]*)\s*(Stück|shares?|units?)(?![\p{L}])/gu;
  const RAW = /(^|[^\p{L}\d.,:\/_])([+\-−]?\d+\.\d{1,4})(?![\d.])(?!,\d)/gu;
  const NOT_DECIMAL = [/^[+\-−]?\d{1,3}\.\d{3}$/, /^(0?[1-9]|1[0-2])\.(19|20)\d\d$/];
  const findings = [];
  const plainBefore = /(×|x|\[)\s*$/;
  const plainAfter = /^\s*(%|pp\b|Pp\b|PP\b|Prozentpunkte|Jahre|years|MB\b|-Fache|times\b)/;

  // Elements whose figures are not amounts and stay in the mode, by the
  // rule (plan D-5: percentages, dates, counts and ratios stay).
  const plainSelectors = args.plainSelectors;

  const inPlain = (el) => {
    for (const sel of plainSelectors) {
      if (el && el.closest && el.closest(sel)) return true;
    }
    return false;
  };

  const amountsIn = (text) => {
    const out = [];
    AMOUNT.lastIndex = 0;
    let m;
    while ((m = AMOUNT.exec(text)) !== null) {
      const start = m.index + m[1].length;
      const before = text.slice(Math.max(0, start - 3), start);
      const after = text.slice(start + m[2].length, start + m[2].length + 16);
      if (plainBefore.test(before) || plainAfter.test(after)) continue;
      out.push(m[2]);
    }
    QUANTITY.lastIndex = 0;
    while ((m = QUANTITY.exec(text)) !== null) out.push(m[2] + " " + m[3]);
    return out;
  };

  const rawIn = (text) => {
    const out = [];
    RAW.lastIndex = 0;
    let m;
    while ((m = RAW.exec(text)) !== null) {
      const start = m.index + m[1].length;
      const after = text.slice(start + m[2].length, start + m[2].length + 16);
      if (plainAfter.test(after) || NOT_DECIMAL.some((re) => re.test(m[2]))) continue;
      out.push(m[2]);
    }
    return out;
  };

  // 1. The visible text, node by node, so a hit names its element.
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const node = walker.currentNode;
    const el = node.parentElement;
    if (!el || el.closest("script, style, template")) continue;
    if (inPlain(el)) continue;
    const rect = el.getBoundingClientRect();
    const style = getComputedStyle(el);
    const visible = rect.width > 0 && rect.height > 0 && style.visibility !== "hidden" && style.display !== "none";
    const hits = amountsIn(node.nodeValue);
    if (el.closest("td, th")) hits.push(...rawIn(node.nodeValue));
    for (const hit of hits) {
      findings.push({ where: visible ? "visible text" : "hidden text", hit, context: describe(el) });
    }
    // Board 01, look C: a hidden figure on the screen is the bar, never its
    // stand-in text (which a string carries where no markup can go).
    if (visible && node.nodeValue.includes("••••")) {
      findings.push({ where: "visible text", hit: "a hidden figure drawn as text, not as the bar", context: describe(el) });
    }
  }

  // 2. Every attribute of every element. One a reader meets (a native
  // tooltip, an accessible name, an input's value) is read like text; one
  // written for a script (`data-*`, `phx-value-*`) is an amount when its
  // name says so and it holds a digit, whatever its form ("1263.00").
  // A chart's geometry is ratios and coordinates (board 02) and is not read.
  const READ = /^(title|aria-label|aria-description|aria-valuetext|alt|placeholder|value|label|content)$/;
  // A form that edits a stored figure opens with the real value (DESIGN.md
  // → Privacy mode, "Forms keep their values"): in a state declared so, an
  // enabled control's value is the operator's to edit and is not read. A
  // disabled or read-only control's value is a fact shown, and is.
  const editable = (el) =>
    args.allowFormValues === true &&
    /^(INPUT|TEXTAREA|SELECT|OPTION)$/.test(el.tagName) &&
    !el.disabled &&
    !el.readOnly &&
    !(el.closest && el.closest("select:disabled, fieldset:disabled"));
  for (const el of document.querySelectorAll("*")) {
    if (inPlain(el)) continue;
    for (const attr of el.attributes) {
      const value = attr.value;
      if (/class=pf-mask/.test(value)) {
        findings.push({ where: "attribute " + attr.name, hit: "a hidden figure's markup inside an attribute", context: describe(el) });
        continue;
      }
      if (attr.name === "value" && editable(el)) continue;
      if (READ.test(attr.name)) {
        for (const hit of amountsIn(value)) {
          findings.push({ where: "attribute " + attr.name, hit, context: describe(el) });
        }
      } else if (new RegExp(args.amountData).test(attr.name) && /\d/.test(value)) {
        findings.push({ where: "attribute " + attr.name, hit: value, context: describe(el) });
      }
    }
  }

  // An input that holds a figure for editing: its value is in the page
  // source whatever its form ("1234.5"). An identifier or a count is not
  // a figure: only a value with a decimal separator, or an input whose
  // name says amount, is read.
  for (const input of document.querySelectorAll("input, textarea")) {
    if (inPlain(input) || editable(input)) continue;
    const value = input.value || input.getAttribute("value") || "";
    const name = (input.getAttribute("name") || "") + " " + (input.id || "");
    if (!/\d/.test(value)) continue;
    if (/^-?\d+[.,]\d+$/.test(value.trim()) || new RegExp(args.amountName, "i").test(name)) {
      findings.push({ where: "input value", hit: value, context: describe(input) + " [" + name.trim() + "]" });
    }
  }

  // 3. A chart's payload: its display strings and its trades.
  for (const node of document.querySelectorAll("script[data-chart-payload]")) {
    let payload = null;
    try {
      payload = JSON.parse(node.textContent);
    } catch (_) {
      findings.push({ where: "chart payload", hit: "unreadable", context: describe(node.parentElement) });
      continue;
    }
    for (const point of payload.points || []) {
      for (const hit of amountsIn(String(point[1]))) {
        findings.push({ where: "chart payload point", hit, context: describe(node.parentElement) });
      }
    }
    for (const tx of payload.txs || []) {
      for (const key of ["quantity", "price"]) {
        if (tx[key] !== undefined && tx[key] !== null && /\d/.test(String(tx[key]))) {
          findings.push({ where: "chart payload trade " + key, hit: String(tx[key]), context: describe(node.parentElement) });
        }
      }
      for (const hit of amountsIn(String(tx.label || ""))) {
        findings.push({ where: "chart payload trade label", hit, context: describe(node.parentElement) });
      }
    }
  }

  function describe(el) {
    if (!el) return "";
    const parts = [];
    let n = el;
    for (let i = 0; n && n !== document.body && i < 4; i++) {
      let s = n.tagName.toLowerCase();
      if (n.id) s += "#" + n.id;
      else if (n.classList.length) s += "." + [...n.classList].slice(0, 2).join(".");
      parts.unshift(s);
      n = n.parentElement;
    }
    return parts.join(" > ");
  }

  return findings;
}

// The page source the server sent for `url`, with the browser's cookies:
// every figure in it is one the page carried before any script ran.
async function sourceFindings(context, url, plainSelectors, amountData, amountName) {
  const response = await context.request.get(url, { headers: { "accept-language": "de-DE" } });
  if (response.status() >= 400) return [{ where: "HTTP status", hit: String(response.status()), context: url }];
  const html = await response.text();
  const page = await context.newPage();
  try {
    await draw(page, html.replace(/<script(?![^>]*data-chart-payload)[\s\S]*?<\/script>/g, ""), { waitUntil: "domcontentloaded" });
    return await page.evaluate(scan, { plainSelectors, amountData, amountName });
  } finally {
    await leave(page);
  }
}

// Two waits on one view in a row (an open state's steps): it connected and
// settled only if every one did.
function both(a, b) {
  return { connected: a.connected && b.connected, settled: a.settled && b.settled, pending: a.pending.concat(b.pending) };
}

// A walk that reads a crashed page checks nothing (the closing act of
// Sprint 26 found one that passed on two pages that answered 500 or
// crashed on a tab): every step is also checked for a failure. An error
// status of any document the page loaded, a page that never connected, a
// page whose loads never landed (`settle`), a LiveView that crashed (LiveView announces it with
// `phx:page-loading-start` of kind "error", counted per document by the
// init script below: the document a navigation leaves announces one as
// its socket closes, and goes with it) or still shows its error class, and
// a step that did not arrive where it was sent, which is how a crashed tab
// looks once LiveView has re-joined at the address before the click.
function watchErrors(context) {
  return context.addInitScript(() => {
    window.__privacyLeakCrashes = 0;
    window.addEventListener("phx:page-loading-start", (event) => {
      if (event.detail && event.detail.kind === "error") window.__privacyLeakCrashes++;
    });
  });
}

async function failures(page, statuses, loaded) {
  const out = statuses.splice(0).map((s) => ({ where: "HTTP status", hit: String(s.status), context: s.url }));
  if (!loaded.connected) out.push({ where: "LiveView", hit: "the page never connected", context: page.url() });
  if (loaded.connected && !loaded.settled) {
    out.push({ where: "LiveView", hit: "the page never settled: a load had not landed when the wait ran out (" + loaded.pending.join(", ") + ")", context: page.url() });
  }
  const state = await page
    .evaluate(() => {
      const crashes = window.__privacyLeakCrashes || 0;
      window.__privacyLeakCrashes = 0;
      return { crashes, error: document.querySelector("[data-phx-main].phx-error, .phx-error") !== null };
    })
    .catch(() => ({ crashes: 0, error: false }));
  if (state.crashes > 0) out.push({ where: "LiveView", hit: "the LiveView crashed (" + state.crashes + "x)", context: page.url() });
  if (state.error) out.push({ where: "LiveView", hit: "the page shows its error state", context: page.url() });
  return out;
}

// The address of a link relative to the walk's base: path and query.
function address(href, current) {
  const url = new URL(href, current);
  return url.pathname + url.search;
}

// The in-page links a page offers to another view of itself: Cash flow's
// facets, "After the sale"'s comparison modes, Wealth's stacked chart (its
// levels and one drilled category, I23), and any link to the same path that
// names a tab. Each is followed by a click (a patch) and later opened as an
// address of its own.
async function inPageLinks(page) {
  return page.$$eval(
    "main a[href]",
    (as) =>
      as
        .filter((a) => {
          const url = new URL(a.getAttribute("href"), location.href);
          if (url.origin !== location.origin || url.pathname !== location.pathname) return false;
          if (a.closest("[data-role='cashflow-facets'], [data-role='hindsight-compare']")) return true;
          // Wealth's stack (I23): its levels, the breadcrumb and one drilled
          // category, each state once; every band and sort is the same
          // markup, and each click runs a walk of its own.
          if (/(^|[?&])level=/.test(url.search.slice(1))) {
            // The TTWROR lines' legend (FR-57, Sprint 28 S4) as the stack's.
            return !!a.closest("[data-role='stack-level'], [data-role='stack-crumbs']") || a === document.querySelector("#stack-legend a") || a === document.querySelector("#lines-legend a");
          }
          return /(^|[?&])(tab|hindsight)=/.test(url.search.slice(1));
        })
        .map((a) => a.getAttribute("href"))
  );
}

function short(findings) {
  const seen = new Set();
  const out = [];
  for (const f of findings) {
    const key = f.where + "|" + f.context + "|" + f.hit;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(f);
  }
  return out;
}

async function main() {
  const base = process.argv[2];
  const pages = JSON.parse(fs.readFileSync(process.argv[3], "utf8"));
  const only = process.env.PRIVACY_LEAK_ONLY || null;
  const browser = await launchChromium();
  const findings = [];
  let visited = 0;
  const amountData = pages.amountData;
  const amountName = pages.amountName;
  const plainSelectors = pages.plainSelectors;
  const sourceChecked = new Set();
  const read = (page, allowFormValues = false) =>
    page.evaluate(scan, { plainSelectors, amountData, amountName, allowFormValues });
  // PRIVACY_LEAK_ONLY=states walks the open states alone.
  const statesOnly = only === "states";
  try {
    for (const viewport of WIDTHS) {
      const context = await browser.newContext({ viewport, locale: "de-DE" });
      // Each document boots in the first theme; `check` reads it in each.
      await context.addInitScript((th) => {
        try {
          localStorage.setItem("portfolixir-theme", th);
        } catch (_) {}
      }, THEMES[0]);
      await watchErrors(context);
      const page = await context.newPage();
      // Every document the page loads, a reload after a failed join too.
      const statuses = [];
      page.on("response", (response) => {
        if (response.request().resourceType() === "document" && response.status() >= 400) {
          statuses.push({ status: response.status(), url: response.url() });
        }
      });

      // The switch itself: off on a first visit, on after one press, and
      // the address carries no choice afterwards.
      await visit(page, base + "/");
      await settle(page);
      const before = await page.getAttribute("#privacy-mode", "aria-pressed");
      if (before !== "false") throw new Error("the switch was pressed on a first visit: " + before);
      await Promise.all([page.waitForURL((u) => !u.search.includes("privacy=")), follow(page, () => page.click("#privacy-mode"))]);
      await settle(page);
      const after = await page.getAttribute("#privacy-mode", "aria-pressed");
      if (after !== "true") throw new Error("the switch did not turn the mode on: " + after);

      const queue = pages.urls.slice();
      const queued = new Set(queue);
      const enqueue = (next) => {
        if (!queued.has(next)) {
          queued.add(next);
          queue.push(next);
        }
      };

      // Reads the page as it stands after a step, its failures first,
      // then once in each theme: each theme's read is a view visited.
      const check = async (label, loaded, allowFormValues = false) => {
        for (const f of await failures(page, statuses, loaded)) findings.push({ page: BOTH + " " + label, ...f });
        for (const theme of THEMES) {
          visited++;
          await showTheme(page, theme);
          for (const f of await read(page, allowFormValues)) findings.push({ page: theme + " " + label, ...f });
        }
      };

      // The in-page views clicked so far at this width. Each is
      // clicked once, from the first page that links it: the address
      // carries the whole view, so a later page's link to it opens the
      // same view, which is read again as an address of its own. Wealth's
      // allocation views were clicked from each of its 22 chart states
      // per theme and width, two thirds of its reads (the Sprint 28
      // closing act, browser job).
      const clicked = new Set();

      // Clicks each in-page link to another view of the page (a patch),
      // checks it arrived there, and queues its address for a visit of
      // its own; the views a click opens are followed the same way.
      const followInPage = async (tag) => {
        for (let round = 0; round < 4; round++) {
          const fresh = (href) => {
            const target = address(href, page.url());
            return target !== address(page.url(), page.url()) && !clicked.has(target);
          };
          const hrefs = (await inPageLinks(page)).filter(fresh);
          if (!hrefs.length) return;
          for (const href of hrefs) {
            const target = address(href, page.url());
            if (!fresh(href)) continue;
            enqueue(target);
            // A link an earlier click took off the page, or one this width
            // does not show, is clicked from the next page that shows it
            // (Wealth's chart levels, gone once a click had opened the
            // allocation tab, were never clicked).
            const link = await page.$(`main a[href="${href.replace(/"/g, '\\"')}"]`);
            if (!link || !(await link.isVisible())) continue;
            clicked.add(target);
            // A patch leaves no page; another view of Wealth is another document.
            const patch = (await link.getAttribute("data-phx-link")) === "patch";
            await (patch ? link.click() : follow(page, () => link.click()));
            await page.waitForURL((u) => u.pathname + u.search === target, { timeout: 5000 }).catch(() => {});
            const loaded = await settle(page);
            const at = address(page.url(), page.url());
            if (at !== target) {
              findings.push({ page: BOTH + " " + tag + " → " + target, where: "LiveView", hit: "the click did not arrive (a crash re-joins at the address before it)", context: at });
            }
            await check(tag + " → " + target, loaded);
          }
        }
      };

      while (queue.length) {
        const path = queue.shift();
        if (statesOnly || (only && !path.startsWith(only))) continue;
        const tag = viewport.width + " " + path;
        const response = await visit(page, base + path).catch((error) => {
          findings.push({ page: BOTH + " " + tag, where: "navigation", hit: String(error && error.message), context: path });
          return null;
        });
        if (response && response.status() >= 400 && !statuses.length) {
          statuses.push({ status: response.status(), url: response.url() });
        }
        await check(tag, await settle(page));

        if (!sourceChecked.has(path)) {
          sourceChecked.add(path);
          const source = await sourceFindings(context, base + path, plainSelectors, amountData, amountName);
          for (const f of source) findings.push({ page: "source " + path, ...f });
        }

        // The area tabs the page links: each is a page of the shell.
        const links = await page.$$eval("#area-tabs a[href]", (as) => as.map((a) => a.getAttribute("href")));
        for (const href of links) {
          const url = new URL(href, base);
          if (url.origin !== new URL(base).origin) continue;
          enqueue(url.pathname + url.search);
        }

        // The page's other views it links in place (a patch).
        await followInPage(tag);
        if (address(page.url(), page.url()) !== path) {
          await visit(page, base + path).catch(() => null);
          await settle(page);
        }

        // The detail tabs it offers (buttons): each is pressed, checked
        // to be the selected one afterwards, and read; the views a tab
        // links in place are followed too.
        const tabs = await page.$$eval("[data-tab-level='2'] [role='tab']", (bs) => bs.map((b) => b.id).filter(Boolean));
        for (const id of tabs) {
          const button = await page.$("#" + id);
          if (!button) {
            findings.push({ page: BOTH + " " + tag + " #" + id, where: "LiveView", hit: "the tab is gone (a crash re-join?)", context: page.url() });
            continue;
          }
          await button.click();
          const loaded = await settle(page);
          const selected = await page.getAttribute("#" + id, "aria-selected").catch(() => null);
          if (selected !== "true") {
            findings.push({ page: BOTH + " " + tag + " #" + id, where: "LiveView", hit: "the pressed tab is not selected (a crash re-joins without it)", context: page.url() });
          }
          await check(tag + " #" + id, loaded);
          await followInPage(tag + " #" + id);
        }

        // The page's own extra views the mode changes (P2): each pressed
        // and read, e.g. Wealth's "Value" series.
        for (const sel of pages.extraClicks) {
          const handle = await page.$(sel);
          if (!handle) continue;
          await handle.click();
          await check(tag + " " + sel, await settle(page));
        }
      }

      // The declared open states (the privacy lens of the closing act):
      // each opened from its page by its own steps, checked to be open,
      // and read; a state that does not open fails the walk.
      for (const openState of pages.openStates || []) {
        if (only && !statesOnly && !openState.url.startsWith(only)) continue;
        const tag = viewport.width + " " + openState.url + " [" + openState.name + "]";
        await visit(page, base + openState.url).catch((error) => {
          findings.push({ page: BOTH + " " + tag, where: "navigation", hit: String(error && error.message), context: openState.url });
        });
        let loaded = await settle(page);
        let opened = true;
        for (const step of openState.steps) {
          try {
            if (step.click) await page.locator(step.click).locator("visible=true").first().click({ timeout: 5000 });
            if (step.upload) await page.setInputFiles(step.upload[0], step.upload[1]);
            loaded = both(loaded, await settle(page));
          } catch (error) {
            opened = false;
            findings.push({ page: BOTH + " " + tag, where: "open state", hit: "a step did not run: " + String(error && error.message).split("\n")[0], context: JSON.stringify(step) });
            break;
          }
        }
        if (opened) {
          const open = await page
            .locator(openState.open)
            .locator("visible=true")
            .first()
            .waitFor({ timeout: 8000 })
            .then(() => true)
            .catch(() => false);
          if (!open) findings.push({ page: BOTH + " " + tag, where: "open state", hit: "the state did not open", context: openState.open });
        }
        await check(tag, loaded, openState.allowFormValues === true);
      }
      await leave(context);
    }

    const unique = short(findings);
    if (unique.length) {
      process.stdout.write(JSON.stringify({ ok: false, error: unique.length + " finding(s): a figure leaked or a page failed", visited, findings: unique.slice(0, 2000) }) + "\n");
    } else {
      process.stdout.write(JSON.stringify({ ok: true, visited }) + "\n");
    }
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message), findings: short(findings).slice(0, 2000) }) + "\n");
  } finally {
    await leave(browser);
  }
}

main().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
