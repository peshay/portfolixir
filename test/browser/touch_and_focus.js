// What a thumb hits and where the keyboard stands, measured in a real
// browser and driven by test/browser/touch_and_focus_test.exs, which boots
// the endpoint on the review seed and passes the base URL, the signed locale
// cookie and the ids it needs as JSON in the only argument. LiveViewTest
// applies no CSS, so no other test sees how large a target is, how the focus
// is drawn or what the sticky top bar covers.
//
// Two walks, one on a touch screen and one with a mouse. Each page is opened
// once and asked for every row of its table; a finding is filed under the
// case it breaks:
//
// - `touch`: what answers a tap at a control, and the size it is drawn at;
// - `menu`: a row's menu beside the control that opened it;
// - `rings`: the focus ring a control reached by keyboard draws;
// - `stops`: where a result or a heading brought into view comes to rest.
//
// Prints one JSON object on stdout: a list of findings per case, all empty
// when everything holds, and how many rows each case measured.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const { base_url: base, ids } = args;
const found = { touch: [], menu: [], rings: [], stops: [], rows: { touch: 0, menu: 0, rings: 0, stops: 0 } };

const TOUCH = 44;

async function context(browser, viewport, touch) {
  const ctx = await browser.newContext({ viewport, hasTouch: touch, isMobile: touch });
  const domain = new URL(base).hostname;
  await ctx.addCookies([{ name: "portfolixir_locale", value: args.locale, domain, path: "/" }]);
  return ctx;
}

// Opens `path` and measures its rows; `run` gets the page to itself before
// the next one opens.
async function at(page, path, run) {
  await row("touch", path, async () => {
    await visit(page, base + path);
    await page.waitForSelector("[data-phx-main].phx-connected");
    await settle(page);
    await run();
  });
}

// Runs one row; one that breaks off is a finding too, and the others run on.
async function row(kind, label, run) {
  found.rows[kind] += 1;
  try {
    await run((finding) => found[kind].push(label + ": " + finding));
  } catch (error) {
    found[kind].push(label + ": " + String(error && error.message).split("\n")[0]);
  }
}

// The first element `selector` matches that is drawn.
function shown(page, selector) {
  return page.locator(selector).locator("visible=true").first();
}

function near(a, b, by = 0.75) {
  return Math.abs(a - b) <= by;
}

// What a control measures: the box it is drawn in, the height it takes from
// what is around it (its box and margins), the line it stands in, the height
// of its own words, and how far around its middle a tap still reaches it.
function measure(locator) {
  return locator.evaluate((el) => {
    el.scrollIntoView({ block: "center", inline: "center" });
    const box = el.getBoundingClientRect();
    const style = getComputedStyle(el);
    const [x, y] = [box.left + box.width / 2, box.top + box.height / 2];
    const answers = (dx, dy) => {
      const hit = document.elementFromPoint(x + dx, y + dy);
      return hit !== null && (hit === el || el.contains(hit));
    };
    const reach = (dx, dy) => {
      let d = 0;
      while (d < 400 && answers(dx * d, dy * d)) d += 0.25;
      return d;
    };
    return {
      width: box.width,
      height: box.height,
      takes: box.height + parseFloat(style.marginTop) + parseFloat(style.marginBottom),
      line: parseFloat(getComputedStyle(el.parentElement).lineHeight),
      words: box.height - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom),
      hit: { width: reach(-1, 0) + reach(1, 0), height: reach(0, -1) + reach(0, 1) }
    };
  });
}

// One control's size. `wide: false` is a word, as wide as its letters;
// `drawn` is the box it is drawn in; `within` says what it may not push
// apart: the `line` of the sentence it stands in, or its own `words`. No
// other control may answer a tap inside the box, so the area that answers is
// at least as large as what is drawn.
async function target(page, label, selector, { least = TOUCH, wide = true, drawn, within } = {}) {
  await row("touch", label, async (report) => {
    const m = await measure(shown(page, selector));
    const said = m.hit.width.toFixed(1) + " x " + m.hit.height.toFixed(1) + " px answer a tap";
    if (m.hit.height < least - 0.5) report(said);
    if (wide && m.hit.width < least - 0.5) report(said);
    if (m.hit.width < m.width - 0.5 || m.hit.height < m.height - 0.5) report("something covers it: " + said + ", it is drawn " + m.width.toFixed(1) + " x " + m.height.toFixed(1));
    if (drawn && !(near(m.width, drawn[0]) && near(m.height, drawn[1]))) report("it is drawn " + m.width.toFixed(1) + " x " + m.height.toFixed(1) + " px, not " + drawn.join(" x "));
    if (within && !(m.takes <= m[within] + 0.5)) report("it takes " + m.takes.toFixed(1) + " px of its " + within + "'s " + m[within].toFixed(1));
  });
}

// The colour or length a token of the page's theme computes to.
function token(page, name, property = "color") {
  return page.evaluate(([name, property]) => {
    const probe = document.createElement("span");
    probe.style[property] = "var(" + name + ")";
    document.body.appendChild(probe);
    const value = getComputedStyle(probe)[property];
    probe.remove();
    return value;
  }, [name, property]);
}

// The ring `drawer` draws while `selector` has the focus from the keyboard.
// `inset` is how many pixels it stands inside the control, where its group,
// its pill or its row clips; `bare` is a field whose frame draws the ring for
// it.
async function ring(page, label, selector, { drawer, bare = false, inset = 0, corner } = {}) {
  await row("rings", label, async (report) => {
    // A key pressed last is what makes the browser show the focus.
    await page.keyboard.press("Shift");
    const control = page.locator(selector).first();
    await control.focus();
    if (!(await control.evaluate((el) => el === document.activeElement))) return report("it does not take the focus");
    const seen = await page.locator(drawer || selector).first().evaluate((el) => {
      el.getAnimations().forEach((animation) => animation.finish());
      const s = getComputedStyle(el);
      return { line: s.outlineWidth + " " + s.outlineStyle, color: s.outlineColor, offset: parseFloat(s.outlineOffset), corner: s.borderTopLeftRadius };
    });
    if (seen.line !== "2px solid" || seen.color !== (await token(page, "--color-accent"))) report("it draws " + seen.line + " " + seen.color + ", not the accent ring");
    else if (seen.offset !== (inset ? -inset : 2)) report("its ring stands at " + seen.offset + " px");
    if (bare && (await control.evaluate((el) => getComputedStyle(el).outlineStyle !== "none"))) report("the field inside draws a second ring");
    if (corner && seen.corner !== (await token(page, corner, "borderTopLeftRadius"))) report("its corners are " + seen.corner);
  });
}

// Brings `selector` into view the way the page does after an action, with
// enough page above and below it to scroll, and measures how far below the
// sticky top bar it stops. An `id` goes through the page's own event, which
// gives it the focus as well; `markup` stands for a result only an action
// brings.
async function stop(page, label, selector, markup) {
  await row("stops", label, async (report) => {
    const seen = await page.evaluate(async ({ selector, markup }) => {
      const content = document.querySelector(".workspace-page") || document.querySelector("main");
      if (markup) content.insertAdjacentHTML("beforeend", markup);
      const room = [document.createElement("div"), document.createElement("div")];
      room.forEach((el) => (el.style.height = "200vh"));
      content.prepend(room[0]);
      content.append(room[1]);
      const drawn = (el) => el.getClientRects().length > 0;
      const el = Array.from(document.querySelectorAll(selector)).find((el) => drawn(el) || el.id);
      if (!el) return { missing: true };
      window.scrollTo(0, 0);
      if (el.id && selector === "#" + el.id) {
        window.dispatchEvent(new CustomEvent("phx:focus-into-view", { detail: { id: el.id } }));
        await new Promise((resolve) => setTimeout(resolve, 50));
      } else {
        el.scrollIntoView({ block: "start" });
      }
      const bar = document.querySelector(".topbar").getBoundingClientRect();
      const answer = {
        gap: el.getBoundingClientRect().top - bar.bottom,
        stuck: bar.top <= 0.5 && window.scrollY > 0,
        focused: !el.id || selector !== "#" + el.id || document.activeElement === el
      };
      room.forEach((el) => el.remove());
      return answer;
    }, { selector, markup });
    if (seen.missing) return report("it is not on the page");
    if (!seen.stuck) report("the page did not scroll under its top bar");
    if (!seen.focused) report("it does not take the focus");
    if (seen.gap < 8 || seen.gap > 24) report("it stops " + seen.gap.toFixed(1) + " px below the top bar");
  });
}

// A dialog's head with a title that wraps: the title keeps 8 px from the
// close button, which keeps its size.
async function head(page, label, selector, size) {
  await row("touch", label, async (report) => {
    const m = await page.locator(selector).first().evaluate((el) => {
      const title = el.querySelector("h2, h3");
      title.textContent = "Nordmeer Schifffahrt und Logistik Beteiligungsgesellschaft ".repeat(5);
      const [a, b] = [title.getBoundingClientRect(), el.querySelector(".icon-button").getBoundingClientRect()];
      return { gap: b.left - a.right, width: b.width, height: b.height, lines: a.height };
    });
    if (m.gap < 7.5) report("the title stands " + m.gap.toFixed(1) + " px from the close button");
    if (!near(m.width, size) || !near(m.height, size)) report("the close button is " + m.width.toFixed(1) + " x " + m.height.toFixed(1) + " px beside a long title");
  });
}

// Presses Escape until `dialog` is gone.
async function dismiss(page, dialog) {
  await page.keyboard.press("Escape");
  await page.waitForSelector(dialog, { state: "detached" });
  await settle(page);
}

async function openLogo(page) {
  await page.click("#row-kebab-" + ids.split_security);
  await page.click("[role='menu'] [phx-value-action='manage_logo']");
  await page.waitForSelector("#logo-override-dialog[open] input[type='file']", { state: "attached" });
  await settle(page);
}

async function openSplit(page) {
  await page.click("[phx-click='open_split_wizard']");
  await page.waitForSelector("#split-wizard-dialog[open] form");
  await settle(page);
}

// Each touch page, its targets and, where the control is drawn there, its
// ring: the keyboard works on a phone's page too.
async function thumb(browser) {
  const ctx = await context(browser, { width: 390, height: 844 }, true);
  const page = await ctx.newPage();

  await at(page, "/dashboards/" + ids.board, async () => {
    await ring(page, "a finding's row", ".attention-item", { corner: "--radius-sm" });
    await ring(page, "a widget's link to a form", ".tax-statements__forms > a");
    await ring(page, "a widget's foot link", ".widget__foot a");
  });

  await at(page, "/portfolio?tab=allocation", async () => {
    await page.tap("details:has(.drift-table) > summary");
    await target(page, "a tip in a table's head", ".drift-table th .metric-tooltip summary", { drawn: [28, 28] });
  });

  await at(page, "/securities", async () => {
    await ring(page, "the search", ".search-field input", { drawer: ".search-field:has(input:focus)", bare: true });
    await page.click(".filter-sheet-toggle");
    await page.waitForSelector(".filter-sheet__head .icon-button", { state: "visible" });
    await target(page, "a sheet's close", ".filter-sheet__head .icon-button", { drawn: [44, 44] });
    await head(page, "a sheet's head", ".filter-sheet__head", TOUCH);
  });

  await at(page, "/securities/" + ids.bond, async () => {
    await target(page, "the pane's close", ".detail-pane-head .icon-button", { drawn: [44, 44] });
    await target(page, "the bond's remedy", ".bond-strip .detail-tab-empty .link-button", { wide: false, within: "line" });
    await ring(page, "an icon button", ".detail-pane-head .icon-button");
    await ring(page, "a tab of the pane", ".detail-pane-tab", { inset: 6 });
  });

  await at(page, "/securities/" + ids.split_security + "?tab=chart", async () => {
    await target(page, "a chart's range", ".range-button", { drawn: [44, 44] });
    await target(page, "a chart's switch", ".chart-toggle", { wide: false });
    await row("touch", "the chart's ranges", async (report) => {
      const boxes = await page.$$eval(".range-button", (els) => els.map((el) => el.getBoundingClientRect()).map((r) => [r.top, r.width]));
      if (boxes.length !== 8) report("there are " + boxes.length);
      if (new Set(boxes.map(([top]) => top)).size !== 1) report("they stand on more than one line");
      if (boxes.some(([, width]) => !near(width, TOUCH, 1.25))) report("they are " + boxes.map(([, width]) => width.toFixed(1)).join(", ") + " px wide");
    });
    await row("touch", "a chart's switch", async (report) => {
      const off = await shown(page, ".chart-toggle").evaluate((el) => {
        const words = document.createRange();
        words.selectNodeContents(el);
        const [a, b] = [words.getBoundingClientRect(), el.getBoundingClientRect()];
        return (a.top + a.bottom) / 2 - (b.top + b.bottom) / 2;
      });
      if (!near(off, 0, 1.5)) report("its words stand " + off.toFixed(1) + " px off its middle");
    });
    await ring(page, "a chart's range", ".range-button", { inset: 2 });
    await ring(page, "a chart's switch", ".chart-toggle");

    await openSplit(page);
    await target(page, "a dialog's close", "#split-wizard-dialog .modal-head .icon-button", { drawn: [44, 44] });
    await ring(page, "a dialog's button", "#split-wizard-dialog .button-ghost");
    for (const [name, value] of [["ratio_numerator", "3"], ["ratio_denominator", "1"], ["date", ids.split_date]]) {
      await page.fill("#split-wizard-form [name='split[" + name + "]']", value);
    }
    const remedy = "#split-wizard-warnings .alert-warning .link-button";
    await page.waitForSelector(remedy);
    await settle(page);
    await target(page, "a warning's remedy", remedy, { wide: false, within: "line" });
    await ring(page, "a warning's remedy", remedy);
    // The refusal's band holds the same markup in another colour.
    await page.$eval("#split-wizard-warnings .alert-warning", (el) => (el.className = "alert-error"));
    const refused = "#split-wizard-warnings .alert-error .link-button";
    await target(page, "a refusal's remedy", refused, { wide: false, within: "line" });
    await ring(page, "a refusal's remedy", refused);
    await head(page, "a dialog's head", "#split-wizard-dialog .modal-head", TOUCH);
    await dismiss(page, "#split-wizard-dialog");
  });

  await at(page, "/portfolios", async () => {
    await target(page, "a chip's plus", ".bucket-chip-add", { drawn: [44, 44] });
    await target(page, "a chip's cross", ".bucket-chip__remove");
    await target(page, "an account's role", ".liquidity-role-field select");
    await target(page, "a balance's button", ".cash-balance__action");
    await target(page, "a role's tip", ".liquidity-role-field summary", { drawn: [28, 28] });
    await ring(page, "a chip's plus", ".bucket-chip-add");
    await ring(page, "a chip's cross", ".bucket-chip__remove", { inset: 2 });
    await target(page, "an account's other buckets", ".bucket-chip--overflow");
    await ring(page, "an account's other buckets", ".bucket-chip--overflow");
    await ring(page, "a page's main button", ".button-primary");
    await row("touch", "a chip's cross", async (report) => {
      const seen = await shown(page, ".bucket-chip__remove").evaluate((el) => {
        const [a, b] = [el.getBoundingClientRect(), el.closest(".bucket-chip").getBoundingClientRect()];
        const s = getComputedStyle(el);
        const corners = [s.borderTopLeftRadius, s.borderBottomLeftRadius, s.borderTopRightRadius, s.borderBottomRightRadius].map(parseFloat);
        return { gap: [b.right - a.right, a.top - b.top, b.bottom - a.bottom], corners, shadow: s.boxShadow, half: a.height / 2 };
      });
      if (seen.gap.some((gap) => gap > 1.5)) report("it stands " + seen.gap.map((g) => g.toFixed(1)).join(", ") + " px inside its chip");
      if (seen.shadow !== "none") report("it casts a shadow of its own");
      const [topLeft, bottomLeft, ...right] = seen.corners;
      if (topLeft !== 0 || bottomLeft !== 0 || right.some((r) => r < seen.half)) report("its corners are not the chip's end: " + seen.corners.join(", "));
    });

    // An answered change, with the cross that dismisses it on its line.
    const role = shown(page, ".liquidity-role-field select");
    await role.selectOption(await role.evaluate((el) => Array.from(el.options).find((o) => !o.selected).value));
    await page.waitForSelector("#accounts-result .inline-result__dismiss");
    await settle(page);
    await target(page, "a result's cross", "#accounts-result .inline-result__dismiss", { drawn: [44, 44], within: "line" });
    await ring(page, "a result's cross", "#accounts-result .inline-result__dismiss");
  });

  await at(page, "/transactions", async () => {
    const kebab = "#transaction-phone-rows .row-actions__kebab";
    await stop(page, "a booking's kebab on the phone", kebab);
    await target(page, "a booking's kebab on the phone", kebab);
    await ring(page, "a booking's kebab on the phone", kebab);
    await openFixedBooking(page);
    const remedy = "#booking-edit-help .link-button";
    await target(page, "a help line's remedy", remedy, { wide: false, within: "line" });
    await ring(page, "a help line's remedy", remedy);
  });

  await at(page, "/tax", () => target(page, "a note's remedy", ".data-note__body .link-button", { wide: false, within: "line" }));

  await at(page, "/risk", async () => {
    await target(page, "a rule's name", ".policy-rule__name", { wide: false });
    await ring(page, "a rule's name", ".policy-rule__name");
    await ring(page, "a second button", ".button-secondary");
  });

  await at(page, "/news", () => target(page, "an item's security", ".news-assign select"));

  await at(page, "/classifications/" + ids.tree, async () => {
    await ring(page, "a category's positions", ".soll-positions-toggle");
    await ring(page, "a plain button", "button.button");
    await ring(page, "a deleting button", ".button-danger");
  });

  // The page remembers a view, and later pages read it: it comes last.
  await at(page, "/portfolio?level=category&view=" + ids.view, async () => {
    await target(page, "the views' page", ".view-switcher__manage", { wide: false });
    await target(page, "the default view", ".view-switcher .button-mini");
    await target(page, "the views' tip", ".view-switcher__help summary", { drawn: [28, 28] });
    await ring(page, "the views' page", ".view-switcher__manage");
    await ring(page, "the default view", ".view-switcher .button-mini");
    await ring(page, "the views' tip", ".view-switcher__help summary");
    await ring(page, "a link in a note", ".data-note a");
    await ring(page, "a link button", ".link-button");
    // Only a remedy inside a sentence grows for the thumb; a link button on
    // a line of its own keeps the line.
    await row("touch", "a link button outside a sentence", async (report) => {
      const m = await measure(shown(page, ".link-button:not(.data-note__body *)"));
      if (m.height > m.words) report("it is padded to " + m.height.toFixed(1) + " px");
    });
    await ring(page, "a band of the stack", ".stack-legend__drill");
    await page.keyboard.press("Enter");
    await page.waitForSelector("#stack-crumbs-current");
    await settle(page);
    await ring(page, "a step up the stack", ".stack-crumbs a");
    await ring(page, "the stack's place", "#stack-crumbs-current");
  });

  // A phone on its side and a tablet, wide enough for the tables and the
  // menu's column and too low for a whole menu.
  await page.setViewportSize({ width: 1180, height: 400 });
  await at(page, "/securities", async () => {
    // A release's name takes one line; the name of a build here takes several.
    await page.$eval("a.sidebar-version__text", (el) => (el.firstChild.textContent = "v1.4.0"));
    await target(page, "the app's version", "a.sidebar-version__text", { wide: false, within: "words" });
    await menus(page);
  });
  await leave(ctx);
}

// The split's drawer, whose fields are fixed: its help line carries the way
// to delete it.
async function openFixedBooking(page) {
  await page.tap("#tx-phone-kebab-" + ids.split_booking);
  await ring(page, "a menu's item", "[role='menu'] [role='menuitem']:not([disabled])");
  await page.tap("[role='menu'] [phx-click='edit_transaction']");
  await page.waitForSelector("#booking-edit-help .link-button");
  await settle(page);
}

// The menus of rows from the top of the window to its foot, where a whole menu
// fits neither above nor below: a menu stands beside its kebab, inside the
// window, and all of it is in reach.
async function menus(page) {
  for (const [place, y] of [["at the top", 100], ["over the middle", 160], ["under the middle", 240], ["at the foot", 370]]) {
    await row("menu", "a row " + place, async (report) => {
      const id = await page.evaluate((y) => {
        const drawn = Array.from(document.querySelectorAll(".row-actions__kebab")).filter((el) => el.getClientRects().length > 0);
        const el = drawn[Math.floor(drawn.length / 2)];
        el.scrollIntoView({ block: "center" });
        const box = el.getBoundingClientRect();
        window.scrollBy(0, (box.top + box.bottom) / 2 - y);
        return el.id;
      }, y);
      await page.tap("#" + id);
      await page.waitForSelector("[role='menu']");
      await settle(page);
      const m = await page.evaluate((id) => {
        const menu = document.querySelector("[role='menu']");
        const a = menu.getBoundingClientRect();
        const b = document.getElementById(id).getBoundingClientRect();
        const items = Array.from(menu.querySelectorAll("[role='menuitem']"));
        const heights = items.map((el) => el.getBoundingClientRect().height);
        menu.scrollTop = menu.scrollHeight;
        const last = items[items.length - 1].getBoundingClientRect();
        return {
          covers: a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom,
          inside: a.top >= 7.5 && a.bottom <= window.innerHeight - 7.5,
          lowest: Math.min(...heights),
          reached: last.bottom <= a.bottom && last.top >= a.top,
          at: (b.top + b.bottom) / 2,
          box: [a.top, a.bottom, b.top, b.bottom].map(Math.round).join(", ")
        };
      }, id);
      if (!near(m.at, y, 2)) report("its kebab stands at " + m.at.toFixed(0) + " px");
      if (m.covers) report("its menu covers the kebab (" + m.box + ")");
      if (!m.inside) report("its menu leaves the window (" + m.box + ")");
      if (m.lowest < TOUCH - 0.5) report("an item is " + m.lowest.toFixed(1) + " px tall");
      if (!m.reached) report("its last item cannot be scrolled into the menu");
      await page.keyboard.press("Escape");
      await page.waitForSelector("[role='menu']", { state: "detached" });
    });
  }
}

// The desktop. A mouse needs no 44 px, so each control keeps the size it is
// drawn at and a remedy the height of its line; and the results and headings
// an action brings into view, on the pages that show them.
async function mouse(browser) {
  const ctx = await context(browser, { width: 1200, height: 900 }, false);
  const page = await ctx.newPage();
  const small = { least: 0 };

  await at(page, "/securities/" + ids.split_security, async () => {
    await target(page, "the pane's close with a mouse", ".detail-pane-head button.icon-button", { ...small, drawn: [30, 30] });
    await target(page, "the pane's link with a mouse", ".detail-pane-head a.icon-button", { ...small, drawn: [30, 30] });
    await openSplit(page);
    await head(page, "a dialog's head with a mouse", "#split-wizard-dialog .modal-head", 30);
    await dismiss(page, "#split-wizard-dialog");
    await openLogo(page);
    await ring(page, "the logo's file", ".logo-override__choose + input", { drawer: ".logo-override__choose" });
    await dismiss(page, "#logo-override-dialog");
    await ring(page, "the securities' result", "#securities-action-result", { corner: "--radius-md" });
    await stop(page, "the securities' result", "#securities-action-result");
  });

  await at(page, "/portfolios", async () => {
    await target(page, "a chip's plus with a mouse", ".bucket-chip-add", { ...small, drawn: [22, 22] });
    const role = shown(page, ".liquidity-role-field select");
    await role.selectOption(await role.evaluate((el) => Array.from(el.options).find((o) => !o.selected).value));
    await page.waitForSelector("#accounts-result .inline-result__dismiss");
    await settle(page);
    await target(page, "a result's cross with a mouse", "#accounts-result .inline-result__dismiss", { ...small, drawn: [22.4, 16], within: "line" });
  });

  await at(page, "/tax", () => target(page, "a note's remedy with a mouse", ".data-note__body .link-button", { ...small, wide: false, within: "line" }));

  await at(page, "/transactions", async () => {
    await ring(page, "the history's heading", "#transaction-history-heading", { corner: "--radius-sm" });
    await stop(page, "the history's heading", "#transaction-history-heading");
    await stop(page, "a booking's kebab", "#transaction-list .row-actions__kebab");
    await stop(page, "the history's result", "#transactions-result .data-note", "<div id='transactions-result'><p class='data-note'>Deleted.</p></div>");
  });

  await at(page, "/classifications/" + ids.tree, async () => {
    await ring(page, "the classification's result", "#classifications-result", { corner: "--radius-md" });
    await stop(page, "the classification's result", "#classifications-result");
  });

  // A correction's result stands on an import's preview alone.
  await at(page, "/imports", async () => {
    await stop(page, "a correction's result", "#import-correction-result", "<div id='import-correction-result' tabindex='-1'>Corrected.</div>");
    await ring(page, "a correction's result", "#import-correction-result", { corner: "--radius-md" });
  });

  await at(page, "/risk", async () => {
    await ring(page, "a section's heading", ".result-focus-fallback", { corner: "--radius-sm" });
    await stop(page, "a section's heading", ".result-focus-fallback");
    await ring(page, "the app's version", "a.sidebar-version__text");
  });

  await at(page, "/predictions", () => ring(page, "a call's security", ".prediction-list-table td.cell-name a"));
  await leave(ctx);
}

(async () => {
  const browser = await launchChromium();
  try {
    await thumb(browser);
    await mouse(browser);
    process.stdout.write(JSON.stringify(found) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
