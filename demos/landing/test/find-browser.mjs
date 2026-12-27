// Home's typing (home.c): letters leave the tiles that have a word beginning so, Backspace and Escape
// take them back, Enter opens the one selected and shows every tile again.
// Usage: node demos/landing/test/find-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest } from "../../../test/browser.mjs";
import { arrive, home, noCard, shell, tiles, until } from "./landing.mjs";

await browserTest("home's typing", { image: "landing", launch: noCard, timeout: 300_000 }, async ({ server, open }) => {
  const { page } = await open({ prompt: null, context: { viewport: { width: 1280, height: 800 } } });
  const { homeTab } = await arrive(page, Date.now(), server);
  await home(page, homeTab);
  const names = async () => Object.keys(await tiles(page));
  const all = await names();
  const shows = (what, check) => until(what, async () => check(await names()), 10_000);
  await page.keyboard.type("pdf");
  await shows("the PDF reader alone", found => found.length === 1 && found[0] === "Evince");
  for (let i = 0; i < 3; i++) await page.keyboard.press("Backspace");
  await shows("every tile after Backspace", found => found.length === all.length);
  await page.keyboard.type("zzz");
  await shows("no tile", found => found.join("") === "");
  await page.keyboard.press("Enter");
  await page.keyboard.press("Escape");
  await shows("every tile after Escape", found => found.length === all.length);
  assert.deepEqual(await names(), all);
  await page.keyboard.type("term");
  await shows("the terminal among the found", found => found.length < all.length && found.includes("Terminal"));
  await page.keyboard.press("Enter");
  await until("the terminal focused", async () => /^window \d+ \d+ \S*focused\S* .*terminal/m.test((await shell(page, "cat /tmp/cher/state")).output), 10_000);
  await shows("every tile once it opened", found => found.length === all.length);
});
