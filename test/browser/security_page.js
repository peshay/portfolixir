// The page of a security and the list it stands in, as a browser draws them
// and runs their scripts, driven by test/browser/security_page_test.exs,
// which boots the endpoint and passes the base URL and the ids it needs as
// JSON in the only argument. LiveViewTest applies no CSS and runs no client
// script, so no other test sees where a row of tabs comes to rest, what a
// key does or where the focus lands.
//
// Each question is asked on the page it needs, a page once at each width;
// `ask` files what it found wrong under its question.
//
// Prints one JSON object on stdout: per question what was wrong, empty when
// everything holds, and how many rows it measured.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, follow, leave } = require("./settle");

const { base_url: base, filters, ...ids } = JSON.parse(process.argv[2]);
const DESKTOP = { width: 1200, height: 800 };
const PHONE = { width: 390, height: 844 };
// The data-quality filters whose list has a word or a button of its own.
const SPEAKS = ["two_scales", "missing_logo", "asset_class_outside_set"];
const found = {};

// One row: `run` answers its findings, a string each. A row that breaks off
// is a finding too, and the next one runs.
async function ask(question, label, run) {
  const answer = (found[question] = found[question] || { rows: 0, wrong: [] });
  answer.rows += 1;
  try {
    for (const finding of await run()) answer.wrong.push(label + ": " + finding);
  } catch (error) {
    answer.wrong.push(label + " broke off: " + String(error && error.message).split("\n")[0]);
  }
}

async function open(page, path) {
  await visit(page, base + path);
  await page.waitForSelector("[data-phx-main].phx-connected");
  await settle(page);
}

// Goes to `path` as a link of the page itself does, without another load: a
// `patch` within the page, a `redirect` to another one.
async function patch(page, path, kind = "patch") {
  await page.evaluate(({ path, kind }) => {
    const link = document.createElement("a");
    link.href = path;
    Object.assign(link.dataset, { phxLink: kind, phxLinkState: "push" });
    document.querySelector("[data-phx-main]").append(link);
    link.click();
  }, { path, kind });
  await page.waitForFunction((path) => location.pathname + location.search === path, path);
}

// In every page: what a row asks of an element, where a row of tabs was
// scrolled to, in order, and who listens to the window's size.
function helpers() {
  window.restedAt = [];
  window.sizeListeners = new Set();
  const [listen, stop] = [window.addEventListener.bind(window), window.removeEventListener.bind(window)];
  window.addEventListener = (type, run, options) => {
    if (type === "resize") window.sizeListeners.add(run);
    listen(type, run, options);
  };
  window.removeEventListener = (type, run, options) => {
    if (type === "resize") window.sizeListeners.delete(run);
    stop(type, run, options);
  };
  document.addEventListener("scroll", (event) => {
    if (event.target.matches && event.target.matches(".area-tabs, .detail-pane-tabs")) window.restedAt.push(event.target.scrollLeft);
  }, true);
  const drawn = (el) => el.getClientRects().length > 0 && el.checkVisibility({ visibilityProperty: true });
  const box = (el) => el.getBoundingClientRect();
  window.look = {
    all: (selector) => Array.from(document.querySelectorAll(selector)).filter(drawn),
    box,
    // The computed values of `el` that are not `wanted`; a wanted one may be
    // a design token.
    differs: (el, wanted) => {
      const probe = document.createElement("span");
      Object.assign(probe.style, wanted);
      document.body.append(probe);
      const [has, should] = [getComputedStyle(el), getComputedStyle(probe)];
      const wrong = Object.keys(wanted).filter((name) => has[name] !== should[name]).map((name) => name + " is " + has[name] + ", not " + should[name]);
      probe.remove();
      return wrong;
    },
    sideways: () => {
      const wide = document.scrollingElement.scrollWidth - document.scrollingElement.clientWidth;
      return wide > 0 ? ["the page scrolls " + wide + " px sideways"] : [];
    }
  };
}

// The first element of `selector` on the screen has these computed values.
function drawnAs(page, selector, wanted) {
  return page.evaluate(({ selector, wanted }) => {
    const els = look.all(selector);
    return els.length === 0 ? [selector + " is not shown"] : look.differs(els[0], wanted).map((wrong) => selector + ": " + wrong);
  }, { selector, wanted });
}

// Makes the window as large as `size` and waits for what that set off: a
// frame, and the frame's own way to its new width.
async function resize(page, size) {
  await page.setViewportSize(size);
  await page.evaluate(async () => {
    await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
    await Promise.all(document.getAnimations().filter((a) => a.effect.getComputedTiming().endTime !== Infinity).map((a) => a.finished.catch(() => {})));
  });
}

// Waits until a row of tabs no longer scrolls.
async function atRest(page, row) {
  await page.evaluate((row) => new Promise((done) => {
    const el = document.querySelector(row);
    let [left, quiet] = [el.scrollLeft, 0];
    const look = () => {
      quiet = el.scrollLeft === left ? quiet + 1 : 0;
      left = el.scrollLeft;
      quiet > 5 ? done() : requestAnimationFrame(look);
    };
    look();
  }), row);
}

// Scrolls a row of tabs to `left` or as far as it goes, and answers where it
// came to rest.
async function scrollRow(page, row, left) {
  await page.evaluate(({ row, left }) => document.querySelector(row).scrollTo({ left, behavior: "instant" }), { row, left });
  await atRest(page, row);
  return page.evaluate((row) => document.querySelector(row).scrollLeft, row);
}

// A row of tabs wider than the phone: a tab starts at the row's left edge,
// the row says which of its ends it stands at, and the `current` tab, where
// one is named, is whole.
async function rests(page, row, current = null) {
  await atRest(page, row);
  return page.evaluate(({ row, current }) => {
    const el = document.querySelector(row);
    const farthest = el.scrollWidth - el.clientWidth;
    if (farthest <= 0) return ["it is not wider than the phone, so nothing is measured"];
    const edge = look.box(el);
    const wrong = [];
    const tab = current && look.box(el.querySelector(current));
    if (tab && (tab.left < edge.left - 1 || tab.right > edge.right + 1)) wrong.push("the current tab stands at " + Math.round(tab.left) + " to " + Math.round(tab.right) + " px");
    const nearest = Math.min(...Array.from(el.children, (tab) => Math.abs(look.box(tab).left - edge.left)));
    if (nearest > 1) wrong.push("no tab starts at its left edge, the nearest " + nearest.toFixed(1) + " px off");
    const ends = { "data-scroll-start": el.scrollLeft <= 2, "data-scroll-end": el.scrollLeft >= farthest - 2 };
    for (const [mark, there] of Object.entries(ends)) if (el.hasAttribute(mark) !== there) wrong.push(mark + (there ? " is missing at " : " stands at ") + Math.round(el.scrollLeft) + " of " + farthest);
    if (window.scrollY !== 0) wrong.push("the page itself was scrolled");
    return wrong;
  }, { row, current });
}

// Scrolled to its end, the row rests there too, also once `act` changed the
// page around it.
async function restsAtEnd(page, row, act = null, current = null) {
  const end = await scrollRow(page, row, 99999);
  if (act) {
    await act();
    await settle(page);
  }
  const wrong = await rests(page, row, current);
  const left = await page.evaluate((row) => document.querySelector(row).scrollLeft, row);
  return Math.abs(left - end) > 1 ? [...wrong, "it moved from its end, " + Math.round(end) + ", to " + Math.round(left)] : wrong;
}

const TABS = "#detail-pane-tabs";
const AREAS = "#area-tabs";
const SELECTED = "[aria-selected='true']";
const CURRENT = "[aria-current='page']";

// Leaves a row's page for the list by a link: the row takes its listener to
// the window's size along.
async function gone(page, label, row, kind) {
  await ask("tabs", label + ", gone", async () => {
    const listeners = () => page.evaluate(() => window.sizeListeners.size);
    const there = await listeners();
    if (there === 0) return ["nothing listens to the window's size, so nothing is measured"];
    await page.evaluate(() => (window.stayed = true));
    await follow(page, () => patch(page, "/securities", kind));
    await page.waitForSelector(row, { state: "detached" });
    await settle(page);
    if (!(await page.evaluate(() => window.stayed))) return ["the page was loaded anew, so nothing is measured"];
    const left = await listeners();
    return left === there - 1 ? [] : ["of " + there + " listeners to the window's size " + left + " are left"];
  });
}

// The rows of tabs on a phone that asked for no motion.
async function rows(page) {
  for (const [label, path, row, current] of [
    ["a security's row", "/securities/" + ids.security + "?tab=events", TABS, SELECTED],
    ["Wealth's row", "/snapshots", AREAS, CURRENT]
  ]) {
    await open(page, path);
    await ask("tabs", label + " on arrival", () => rests(page, row, current));
    await ask("tabs", label + " on arrival, without motion", async () => {
      const stops = await page.evaluate(() => Array.from(new Set(window.restedAt)));
      return stops.length === 1 ? [] : ["it scrolled by way of " + stops.length + " places"];
    });
    await ask("tabs", label + ", at its end", () => restsAtEnd(page, row));
    await ask("tabs", label + ", let go in a tab's first pixels", async () => {
      await scrollRow(page, row, 10);
      return rests(page, row);
    });
    await ask("tabs", label + ", under a thumb", () => page.evaluate((row) => {
      const el = document.querySelector(row);
      const low = Array.from(el.children).filter((tab) => look.box(tab).height < 44);
      return [
        ...(getComputedStyle(el).overflowX === "auto" ? [] : ["a thumb cannot scroll it"]),
        ...low.map((tab) => "„" + tab.textContent.trim() + "“ is " + look.box(tab).height + " px high")
      ];
    }, row));
    // 700 px is still a width without the sidebar. Past it the sidebar takes
    // its room over 180 ms, after the row has measured itself: not asked here.
    for (const width of [700, PHONE.width]) {
      await resize(page, { ...PHONE, width });
      await ask("tabs", label + ", its window now " + width + " px wide", () => restsAtEnd(page, row));
    }
  }
  await ask("tabs", "Wealth's current tab, bold", () => page.evaluate((current) => {
    const tab = document.querySelector(current);
    const label = tab.querySelector(".area-tab__label");
    const [bold, wide] = [getComputedStyle(label).fontWeight, look.box(tab).width];
    tab.classList.remove("is-active");
    tab.removeAttribute("aria-current");
    const [plain, narrow] = [getComputedStyle(label).fontWeight, look.box(tab).width];
    if (bold === plain) return ["it is not bold, so nothing is measured"];
    return Math.abs(wide - narrow) > 0.5 ? ["being current makes it " + (wide - narrow).toFixed(1) + " px wider"] : [];
  }, AREAS + " " + CURRENT));
  await gone(page, "Wealth's row", AREAS, "redirect");
  await open(page, "/portfolio");
  await ask("tabs", "Wealth's row after another period, which its links name", () => restsAtEnd(page, AREAS, async () => {
    const link = AREAS + " a";
    const before = await page.getAttribute(link, "href");
    await page.evaluate(() => document.querySelector("[phx-click='select_period'][aria-pressed='false']").click());
    await page.waitForFunction(({ link, before }) => document.querySelector(link).getAttribute("href") !== before, { link, before });
  }));

  // The bond's note links to the quotes, whose tab stands under the row's
  // right edge; the server selects it.
  await open(page, "/securities/" + ids.bond);
  await ask("tabs", "a tab the page itself selected", async () => {
    await follow(page, () => page.click("[data-role='two-scales-reverse-note'] a"));
    await page.waitForSelector("#detail-tab-quotes" + SELECTED);
    await settle(page);
    return rests(page, TABS, SELECTED);
  });
  await ask("tabs", "a tab chosen at the row's end", () => {
    const last = TABS + " [role='tab']:last-child";
    const choose = async () => {
      await page.click(last);
      await page.waitForSelector(last + SELECTED);
    };
    return restsAtEnd(page, TABS, choose, SELECTED);
  });
}

// The tabs of the page that `rows` left open.
async function keys(page) {
  await ask("keys", "the arrow keys, Home and End", async () => {
    const tabs = await page.$$eval(TABS + " [role='tab']", (els) => els.map((el) => el.id));
    const last = tabs.length - 1;
    const wrong = [];
    await page.focus("#" + tabs[last]);
    for (const [key, wanted] of [["ArrowRight", 0], ["ArrowRight", 1], ["ArrowLeft", 0], ["ArrowLeft", last], ["Home", 0], ["End", last]]) {
      const top = await page.evaluate(() => window.scrollY);
      await page.keyboard.press(key);
      const there = await page.waitForFunction((id) => document.activeElement.id === id && document.activeElement.matches("[aria-selected='true']"), tabs[wanted], { timeout: 5000 }).catch(() => null);
      if (!there) return [...wrong, key + " does not select " + tabs[wanted] + ", the focus is on " + (await page.evaluate(() => document.activeElement.id))];
      await settle(page);
      if ((await page.evaluate(() => window.scrollY)) !== top) wrong.push(key + " scrolls the page");
    }
    return wrong;
  });
  await ask("keys", "a tab whose panel is on the way", async () => {
    await page.evaluate(() => window.liveSocket.enableLatencySim(1500));
    await page.click("#detail-tab-chart");
    const waits = await page.evaluate(() => {
      const tab = document.querySelector("#detail-tab-chart");
      if (tab.matches("[aria-selected='true']")) return ["its panel was there at once, so nothing is measured"];
      const ring = getComputedStyle(tab, "::after");
      return [...look.differs(tab, { cursor: "progress", color: "var(--color-accent)" }), ...(ring.content !== "none" && ring.display !== "none" ? [] : ["it shows no ring"])];
    });
    await page.evaluate(() => window.liveSocket.disableLatencySim());
    await page.waitForSelector("#detail-tab-chart" + SELECTED);
    return waits;
  });
  await gone(page, "a security's row", TABS, "patch");
}

// A security's tabs on the phone.
async function phone(page) {
  const security = "/securities/" + ids.security;
  await open(page, security + "?tab=trades");
  await ask("phone", "the trades", () => page.evaluate(() => look.sideways()));
  await ask("phone", "the labelled tip", () => page.evaluate(() => {
    const [pill] = look.all("[data-role='lot-decomposition-info'] > summary");
    if (!pill) return ["it is not shown"];
    const range = document.createRange();
    range.selectNodeContents(pill);
    const [words, edge] = [range.getBoundingClientRect(), look.box(pill)];
    const wrong = [];
    if (words.left < edge.left || words.right > edge.right || edge.left < 0) wrong.push("its words stand at " + Math.round(words.left) + " to " + Math.round(words.right) + " px, it at " + Math.round(edge.left) + " to " + Math.round(edge.right));
    if (edge.height < 28) wrong.push("it is " + edge.height + " px high");
    return wrong;
  }));
  await ask("phone", "a closed trade", () => page.evaluate(() => {
    if (look.all("#detail-closed-trades-table").length > 0) return ["the table is shown"];
    const rows = look.all("#detail-closed-trades-phone-rows .phone-row");
    if (rows.length === 0) return ["no row is shown"];
    return rows.flatMap((row, i) => {
      const [body, figures, more] = Array.from(row.children, look.box);
      const end = look.box(row).right - parseFloat(getComputedStyle(row).paddingRight);
      return more || figures.top >= body.bottom || Math.abs(figures.right - end) > 1 ? ["row " + (i + 1) + "'s figures do not stand at its end, beside its days"] : [];
    });
  }));
  await ask("phone", "an unmatched sale", () => page.evaluate(() => {
    for (const el of document.querySelectorAll("#detail-closed-trades-note details")) el.open = true;
    const days = look.all("#detail-closed-trades-note .excluded-list li > :first-child");
    if (days.length === 0) return ["none is shown"];
    return days.flatMap((el) => {
      const [day, quantity] = [look.box(el), look.box(el.nextElementSibling)];
      return quantity.top < day.bottom && quantity.left > day.right ? [] : ["its quantity does not stand beside its day"];
    });
  }));

  await open(page, "/securities/" + ids.delivered + "?tab=holdings");
  await ask("phone", "a position without a cost", () => page.evaluate(() => (look.all("td.trade-pa--na").length === 0 ? ["none is shown"] : look.sideways())));

  await open(page, security + "?tab=predictions");
  await ask("phone", "a resolved call", () => page.evaluate(() => {
    const [facts] = look.all(".prediction-entry--hit .prediction-entry__facts");
    if (!facts) return ["none is shown"];
    const columns = new Set(Array.from(facts.children, (fact) => Math.round(look.box(fact).left))).size;
    return columns === 2 ? [] : ["its facts stand in " + columns + " column(s)"];
  }));
  // The badge says how a call turned out. A green excess beside a missed
  // "underperforms" would say the opposite.
  for (const state of ["hit", "miss"]) await ask("phone", "the excess of a " + state, () => drawnAs(page, ".prediction-entry--" + state + " [data-role='prediction-excess']", { color: "var(--color-text)" }));
  await ask("phone", "a call that was right", () => drawnAs(page, ".prediction-entry--hit", { borderLeftColor: "var(--color-positive)" }));
}

// What the pointer reads at `x`, a place in the plot's own units, and what
// the server wrote for it.
async function hovered(page, x) {
  const place = await page.evaluate((x) => {
    const plot = look.box(document.querySelector("svg.security-chart"));
    return { x: plot.left + (x * plot.width) / 960, y: plot.top + plot.height / 2 };
  }, x);
  await page.mouse.move(place.x, place.y);
  return page.evaluate(() => {
    const tip = document.querySelector(".chart-tooltip");
    return tip.hidden ? null : Array.from(tip.children, (line) => line.textContent);
  });
}

async function chart(page) {
  await open(page, "/securities/" + ids.security + "?tab=chart");
  await page.evaluate(() => document.querySelector("svg.security-chart").scrollIntoView({ block: "center" }));
  const read = (label, pick, lines) => ask("chart", label, async () => {
    const payload = await page.evaluate(() => JSON.parse(document.querySelector("script[data-chart-payload]").textContent));
    const { point, trade } = pick(payload);
    const wanted = [point[4], point[1], ...(trade ? [trade.label] : [])];
    if (wanted.length !== lines || wanted.some((words) => !words)) return ["the server wrote " + JSON.stringify(wanted)];
    const seen = await hovered(page, point[2]);
    return JSON.stringify(seen) === JSON.stringify(wanted) ? [] : ["it reads " + JSON.stringify(seen) + ", the server wrote " + JSON.stringify(wanted)];
  });
  const near = (payload, x) => payload.points.reduce((a, b) => (Math.abs(b[2] - x) < Math.abs(a[2] - x) ? b : a));
  await read("a day with a trade", (payload) => ({ point: near(payload, payload.txs[0].x), trade: payload.txs[0] }), 3);
  await read("a day without one", (payload) => ({ point: payload.points[0] }), 2);
  await ask("chart", "the pointer gone", async () => {
    if (!(await hovered(page, 500))) return ["nothing stands under it, so nothing is measured"];
    await page.mouse.move(1, 1);
    return page.evaluate(() => look.all(".chart-tooltip, .chart-crosshair").map((el) => "." + el.className + " stays"));
  });
  await page.click("[phx-click='toggle_detail_percent_mode']");
  await page.waitForSelector("[phx-click='toggle_detail_percent_mode'][aria-pressed='true']");
  await settle(page);
  await read("in percent", (payload) => ({ point: payload.points[payload.points.length - 1] }), 2);

  // Each way out of the custom range, from within its popover.
  const range = "#detail-period-custom";
  const within = (days) => new Date(Date.now() - days * 86400000).toISOString().slice(0, 10);
  for (const [way, act] of [
    ["Esc", () => page.keyboard.press("Escape")],
    ["Cancel", () => page.click(range + " button[phx-click]")],
    ["a range applied", async () => {
      await page.fill("#detail-range-from", within(40));
      await page.fill("#detail-range-to", within(20));
      await page.click(range + " [type='submit']");
      await page.waitForSelector("[data-role='custom-range-chip']");
    }]
  ]) await ask("focus", "the custom range after " + way, async () => {
    if (!(await page.evaluate((range) => document.querySelector(range).open, range))) await page.click(range + " > summary");
    await page.focus("#detail-range-from");
    await act();
    await page.waitForFunction((range) => !document.querySelector(range).open, range, { timeout: 5000 }).catch(() => null);
    return page.evaluate((range) => {
      const [popover, active] = [document.querySelector(range), document.activeElement];
      return [
        ...(popover.open ? ["its popover is still open"] : []),
        ...(active === popover.querySelector("summary") ? [] : ["the focus is on " + (active.id || active.tagName) + ", not on its trigger"])
      ];
    }, range);
  });
  await settle(page);
}

async function list(page) {
  await open(page, "/securities?dq=two_scales");
  await ask("list", "a row", async () => [
    ...(await drawnAs(page, "body", { fontSize: "13px" })),
    ...(await drawnAs(page, "#securities-table tbody td", { fontSize: "12px", padding: "7px 9px" }))
  ]);
  await ask("list", "the top bar", () => page.evaluate(() => {
    const [bar] = look.all(".topbar");
    return look.box(bar).height === 52 ? [] : ["it is " + look.box(bar).height + " px high"];
  }));
  await ask("list", "the page's scale", () => page.evaluate(() => {
    const wrong = [];
    for (let el = document.querySelector("#securities-table"); el; el = el.parentElement) {
      const { zoom, transform, scale } = getComputedStyle(el);
      if (zoom !== "1" || transform !== "none" || scale !== "none") wrong.push(el.tagName.toLowerCase() + " is scaled");
    }
    return wrong;
  }));
  await ask("list", "a head that sorts", async () => [
    ...(await drawnAs(page, "#securities-table .sort-toggle", { backgroundColor: "transparent", boxShadow: "none", borderTopWidth: "0px" })),
    ...(await page.evaluate(() => (getComputedStyle(look.all("#securities-table .sort-toggle")[0], "::after").borderBottomWidth === "1px" ? [] : ["it shows no arrow"])))
  ]);

  // Whatever a data-quality filter says stands between the chips and the
  // list, `side` px from the panel's edges. The bars run from edge to edge.
  const says = (side) => page.evaluate((side) => {
    const panel = document.querySelector("#securities-panel");
    const own = Array.from(panel.children).filter((el) => look.box(el).height > 0);
    const bars = own.filter((el) => el.matches(".toolbar, .control-bar, .filter-chips"));
    const [above, below] = [Math.max(...bars.map((el) => look.box(el).bottom)), look.box(document.querySelector("#securities-workspace")).top];
    return own.filter((el) => !bars.includes(el) && el.id !== "securities-workspace").map((el) => {
      const [edge, block] = [look.box(panel), look.box(el)];
      const gaps = [block.left - edge.left, edge.right - block.right];
      const notes = Array.from(el.querySelectorAll(".data-note"), look.box);
      const apart = notes.slice(1).map((note, i) => note.top - notes[i].bottom);
      return [
        ...(gaps.every((gap) => Math.abs(gap - side) <= 1.5) ? [] : ["it stands " + gaps.map(Math.round).join(" and ") + " px from the panel's edges, not " + side]),
        ...(block.top >= above && block.bottom <= below ? [] : ["it does not stand between the chips and the list"]),
        ...(apart.every((gap) => gap === 8) ? [] : ["its notes stand " + apart.join(", ") + " px apart"])
      ];
    });
  }, side);
  for (const filter of filters) {
    await patch(page, "/securities?dq=" + filter);
    await ask("says", filter, async () => {
      const wide = await says(24);
      await resize(page, PHONE);
      const narrow = await says(14);
      await resize(page, DESKTOP);
      if (wide.length !== narrow.length) return ["it says " + wide.length + " things on a desktop, " + narrow.length + " on a phone"];
      return wide.length === 0 && SPEAKS.includes(filter) ? ["it says nothing"] : [...wide, ...narrow].flat();
    });
  }

  // The row it was asked for is gone: the page scrolls to its answer, below
  // the bar that stays, and gives it the focus. In a low window two rows are
  // a page long enough to scroll.
  await patch(page, "/securities?dq=two_scales");
  await resize(page, { ...PHONE, height: 200 });
  await ask("focus", "a note that comes into view", async () => {
    await page.evaluate(() => {
      window.scrollTo(0, 99999);
      window.dispatchEvent(new CustomEvent("phx:focus-into-view", { detail: { id: "securities-action-result" } }));
    });
    await page.waitForFunction(() => document.activeElement.id === "securities-action-result", null, { timeout: 5000 });
    return page.evaluate(() => {
      const top = look.box(document.activeElement).top;
      return [...(Math.abs(top - 64) <= 1 ? [] : ["it stands " + top + " px from the window's top"]), ...look.differs(document.activeElement, { outline: "2px solid var(--color-accent)" })];
    });
  });
  await resize(page, DESKTOP);
}

async function tabs(page) {
  await open(page, "/snapshots");
  await ask("tabs", "Wealth's row under a mouse", () => page.evaluate((row) => {
    const el = document.querySelector(row);
    const low = Array.from(el.children, (tab) => look.box(tab).height).filter((height) => height < 34);
    const whole = el.scrollWidth <= el.clientWidth && ["data-scroll-start", "data-scroll-end"].every((mark) => el.hasAttribute(mark));
    return [...(low.length === 0 ? [] : ["a tab is " + low[0] + " px high"]), ...(whole ? [] : ["it says that there is more, or scrolls"])];
  }, AREAS));

  await open(page, "/securities/" + ids.security + "?tab=trades");
  await ask("list", "a security's pane", () => drawnAs(page, ".detail-pane", { padding: "12px" }));
  for (const [label, selector, color] of [
    ["a gain", "td.is-positive", "var(--color-positive)"],
    ["a loss", "td.is-negative", "var(--color-danger)"],
    ["a figure there is none of", "td.trade-pa--na", "var(--color-text-muted)"]
  ]) await ask("list", label, () => drawnAs(page, "#detail-closed-trades-table " + selector, { color }));
  await ask("list", "what stands around the closed trades", async () => [
    ...(await drawnAs(page, "#detail-closed-trades-note", { margin: "0px 0px 8px" })),
    ...(await drawnAs(page, "#detail-closed-trades-basis", { marginTop: "8px" }))
  ]);

  // A headline the entry cannot take, in each of the two forms that write one.
  const refused = (label, form) => ask("focus", label, async () => {
    await page.fill(form + " [name$='[headline]']", "x".repeat(81));
    await page.fill(form + " [name$='[body]']", "Synthetic finding.");
    await page.click(form + " [type='submit']");
    await page.waitForSelector(form + " [aria-invalid='true']");
    await page.focus(form + " [name$='[body]']");
    return drawnAs(page, form + " [name$='[headline]']", { borderColor: "var(--color-danger)" });
  });
  await open(page, "/securities/" + ids.security + "?tab=research");
  await refused("a refused headline", "#research-entry-form");
  await patch(page, "/securities/" + ids.security + "?tab=news");
  await page.click("#security-stories-table button[phx-click='open_promotion']");
  await refused("a refused headline of a story", "#story-promotion-form");

  // The release takes the note its button stands in off the page.
  await open(page, "/securities/" + ids.security + "?tab=quotes");
  const lands = (label, wanted) => ask("focus", label, async () => {
    const there = await page.waitForFunction((wanted) => document.activeElement.matches(wanted), wanted, { timeout: 5000 }).catch(() => null);
    return there ? [] : ["it is on " + (await page.evaluate(() => document.activeElement.id || document.activeElement.tagName))];
  });
  const dismiss = "#quotes-release-result .inline-result__dismiss";
  await page.clock.install();
  await page.click("[data-role='release-manual-quotes']");
  await page.click("[data-role='quote-release-confirm']");
  await page.waitForSelector("#quote-release-dialog", { state: "detached" });
  await lands("the focus after a release", dismiss);
  // A minute passes on the page's clock: whatever its scripts put off is due.
  // It waits for the page first, which loads itself anew when a message to
  // the server has no answer after thirty seconds.
  await ask("focus", "the answer a minute later", async () => {
    await settle(page);
    await page.clock.fastForward(60000);
    await settle(page);
    return (await page.isVisible(dismiss)) ? [] : ["it is gone, and nobody dismissed it"];
  });
  await page.keyboard.press("Enter");
  await lands("the focus after its answer is dismissed", "#detail-tab-quotes");
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const [options, walks] of [
      [{ viewport: PHONE, hasTouch: true, isMobile: true, reducedMotion: "reduce" }, [rows, keys, phone]],
      [{ viewport: DESKTOP }, [chart, list, tabs]]
    ]) {
      const context = await browser.newContext({ ...options, locale: "de-DE" });
      await context.addInitScript(helpers);
      const page = await context.newPage();
      for (const walk of walks) await walk(page);
      await leave(context);
    }
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(found) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
