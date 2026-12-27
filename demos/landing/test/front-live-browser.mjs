// The front page as a visitor meets it: Dolly drawn over the page's HTML (site/front.mjs), under the site's own policy.
// It opens a card in a window by a key and Back closes it; where the graphics card is one in software it starts once more
// without it; a program opens a link of the page's only right after the visitor's press, else the page asks; the HTML is what is left where the image does not come, and what ?plain asks for.
// Usage: node demos/landing/test/front-live-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { siteContentSecurityPolicy } from "../../../scripts/serve.mjs";
import { browserTest } from "../../../test/browser.mjs";
import { delay } from "../../browser.mjs";

const domain = new URL("../../../sites/slopshare.dev/", import.meta.url);
let gone = false; // the image's page does not come
async function handle(request, response, path, headers) {
  if (gone && path === "/landing") return response.writeHead(404, headers).end(), true;
  const picture = /^\/front\/[\w-]+\.webp$/.test(path);
  if (path !== "" && !picture) return false;
  response.writeHead(200, { ...headers, "content-type": picture ? "image/webp" : "text/html; charset=utf-8" })
    .end(await readFile(new URL(picture ? path.slice(1) : "index.html", domain)));
  return true;
}

await browserTest("the front page in Dolly", { image: "landing", timeout: 120_000,
  server: { handle, responseHeaders: { "content-security-policy": siteContentSecurityPolicy } } }, async ({ name, browser, server }) => {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  const shown = () => page.waitForFunction(() => /\b(live|plain)\b/.exec(document.documentElement.className)?.[0], null, { timeout: 60_000 }).then(found => found.jsonValue());
  await page.goto(`${server.origin}/`);
  assert.equal(await shown(), "live");
  if (name === "chromium") assert.ok(await page.evaluate(() => document.querySelector(".computer").dollyFiles), "a card in software is still used");
  assert.equal(await page.locator("main").isVisible(), false, "the HTML shows beside it");
  // Its card is found by its name, once home has the keys.
  const dolly = page.frame({ url: /\/landing\// });
  await dolly.waitForFunction(() => globalThis.__dolly?.inputTransport?.leased());
  await page.keyboard.type("house of", { delay: 60 });
  await page.keyboard.press("Enter");
  await page.locator('.dolly-window iframe[src*="shakira"]').waitFor({ timeout: 20_000 });
  assert.equal(page.context().pages().length, 1, "a tab was opened");
  await page.evaluate(() => history.back());
  await page.waitForFunction(() => !document.querySelector(".dolly-window"));
  assert.equal(new URL(page.url()).pathname, "/");
  assert.equal(await shown(), "live");

  // A terminal, whose command names the same card long after the last key: a note asks, and nothing opens.
  await page.keyboard.press("Escape");
  await page.keyboard.type("terminal", { delay: 60 });
  await page.keyboard.press("Enter");
  await delay(3000);
  const card = await page.evaluate(() => Object.entries(document.querySelector(".computer").dollyLinks).find(([, { href }]) => href.endsWith("/shakira/"))[0]);
  await page.keyboard.type(`sleep 7; href ${card}`);
  await page.keyboard.press("Enter");
  await delay(10_000); // In silence: a look by Playwright counts as the visitor's press.
  await dolly.locator("#href-offer a").waitFor({ timeout: 5_000 });
  assert.equal(await page.locator(".dolly-window").count(), 0, "a program opened a window without a press");

  await page.goto(`${server.origin}/?plain`);
  assert.ok(await page.locator("main").isVisible() && !await page.locator(".computer").count(), "?plain is not the HTML alone");
  gone = true;
  await page.goto(`${server.origin}/`);
  await page.locator("main").waitFor({ timeout: 10_000 });
  gone = false;
});
