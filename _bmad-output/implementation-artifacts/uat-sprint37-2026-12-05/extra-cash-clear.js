// Sprint 37 UAT, a side check of step 3: a blank cash field, saved, clears
// the view's cash target (after instance only).
//   UAT_TOKEN=<local token> node extra-cash-clear.js <base url> <tree id> <view id>
const { settle, open, text } = require("./lib.js");
(async () => {
  const [base, tree, view] = process.argv.slice(2);
  const get = async () => (await (await fetch(`${base}/api/v1/portfolios/1/cash_target?view=${view}`, { headers: { Authorization: `Bearer ${process.env.UAT_TOKEN}` } })).json()).data;
  const { browser, page } = await open(1200);
  await page.goto(`${base}/classifications/${tree}?view=${view}`); await settle(page);
  console.log("before", JSON.stringify(await get()), await text(page, "[data-role=soll-sum-parts]"), await text(page, "[data-role=soll-sum]"));
  const f = page.locator("#soll-cash-target"); await f.click(); await f.press("Control+a"); await f.press("Delete");
  await page.keyboard.press("Enter"); await settle(page);
  console.log("after", JSON.stringify(await get()), await text(page, "[data-role=soll-sum-parts]"), await text(page, "[data-role=soll-sum]"), await text(page, "[data-role=soll-remainder]"), (await text(page, "[role=status], [role=alert]")).filter(Boolean)[0], await text(page, "[data-role=soll-cash-read]"));
  // and typed with a comma, as a German keyboard would
  await f.click(); await page.keyboard.type("22,3232"); console.log("typed comma ->", await f.inputValue());
  await f.press("Control+a"); await f.press("Delete"); await page.keyboard.type("22.3232"); await page.keyboard.press("Enter"); await settle(page);
  console.log("restored", JSON.stringify(await get()), (await text(page, "[role=status], [role=alert]")).filter(Boolean)[0]);
  await browser.close();
})();
