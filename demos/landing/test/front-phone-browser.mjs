// The front page in HTML (?plain) under a phone's fingers, in Chrome: a flick that starts on a card or a program scrolls and opens
// nothing, on phones, one on its side and a tablet; nothing moves when the font comes late; text at twice its size
// leaves no room to the side; no word is broken in two; no script hears of the scrolling. However many demos there are, no row of them has a hole.
// The page alone, without an image.
// Usage: node demos/landing/test/front-phone-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { extname } from "node:path";
import { mimeTypes } from "../../../scripts/serve.mjs";
import { browserTest } from "../../../test/browser.mjs";
import { delay } from "../../browser.mjs";

const domain = new URL("../../../sites/slopshare.dev/", import.meta.url);
const FONT = /IosevkaTerm-SemiBold-page\.woff$/;
async function handle(request, response, path, headers) {
  const front = /^\/front\/[\w-]+\.webp$/.test(path);
  if (path !== "" && !front) return false;
  const body = await readFile(new URL(front ? path.slice(1) : "index.html", domain));
  response.writeHead(200, { ...headers, "content-type": front ? "image/webp" : mimeTypes.get(extname("index.html")) }).end(body);
  return true;
}

await browserTest("the front page on a phone", { image: null, browsers: ["chromium"], timeout: 180_000, server: { handle } }, async ({ browser, server }) => {
  for (const [width, height] of [[320, 568], [360, 640], [390, 844], [430, 932], [844, 390], [820, 1180]]) {
    const context = await browser.newContext({ viewport: { width, height }, isMobile: true, hasTouch: true }), size = `${width}x${height}`;
    const page = await context.newPage(), devtools = await context.newCDPSession(page);
    await page.addInitScript(() => {
      globalThis.shifts = [];
      new PerformanceObserver(list => shifts.push(...list.getEntries().map(({ value }) => value))).observe({ type: "layout-shift", buffered: true });
    });
    // The font arrives when the page has been read with the device's own.
    await context.route(FONT, async route => { await delay(600); await route.continue(); });
    await page.goto(`${server.origin}/?plain`);
    // Asked before Playwright's own scripts come, which listen for touches themselves.
    for (const [expression, depth] of [["window", 1], ["document", -1]]) {
      const { result: { objectId } } = await devtools.send("Runtime.evaluate", { expression });
      const { listeners } = await devtools.send("DOMDebugger.getEventListeners", { objectId, depth });
      assert.deepEqual(listeners.map(({ type }) => type).filter(type => /^(touch|wheel|mousewheel|scroll|pointermove|pointerdown)/.test(type)), [],
        `${size}: a finger or a wheel waits for the page's scripts`);
    }
    await page.waitForFunction(() => document.fonts.check('600 17px "Dolly IosevkaTerm SemiBold"'));
    await delay(300);
    assert.deepEqual(await page.evaluate(() => shifts), [], `${size}: what moved when the font came`);
    for (const selector of [".card", ".tiles a", ".jump a"]) {
      await page.locator(selector).first().evaluate((link, height) => scrollTo(0, link.getBoundingClientRect().top + scrollY - height / 2), height);
      await delay(100);
      const [from, x, y] = await page.locator(selector).first().evaluate(link => {
        const { left, top } = link.getBoundingClientRect();
        return [scrollY, left + 20, top + 20];
      });
      const touch = (type, at) => devtools.send("Input.dispatchTouchEvent", { type, touchPoints: at === undefined ? [] : [{ x: x + at / 20, y: y - at }] });
      await touch("touchStart", 0);
      for (let moved = 15; moved <= height * 0.3; moved += 15) { await touch("touchMove", moved); await delay(8); }
      await touch("touchEnd");
      await delay(500);
      assert.ok(await page.evaluate(() => scrollY) > from + 40, `${size}: a flick from ${selector} scrolls`);
      assert.deepEqual([await page.locator(".dolly-window").count(), new URL(page.url()).pathname], [0, "/"], `${size}: a flick from ${selector} opens nothing`);
    }
    assert.deepEqual(await page.evaluate(() => {
      const broken = [], texts = document.createTreeWalker(document.querySelector("main"), NodeFilter.SHOW_TEXT), range = new Range();
      while (texts.nextNode()) for (const { 0: word, index } of texts.currentNode.data.matchAll(/\S+/g)) {
        range.setStart(texts.currentNode, index), range.setEnd(texts.currentNode, index + word.length);
        if (new Set([...range.getClientRects()].map(({ top }) => Math.round(top))).size > 1) broken.push(word);
      }
      return broken;
    }), [], `${size}: words broken in two`);
    // The person's own text size, twice the usual.
    await devtools.send("Page.setFontSizes", { fontSizes: { standard: 32, fixed: 26 } });
    await page.reload();
    assert.equal(await page.evaluate(() => getComputedStyle(document.documentElement).fontSize), "34px");
    assert.ok(await page.evaluate(() => document.scrollingElement.scrollWidth - document.documentElement.clientWidth) <= 0, `${size}: room to the side at twice the text size`);
    await context.close();
  }
  // Packaging leaves out the demos whose image is missing: any of them, here the first ones.
  for (const width of [320, 390, 600, 740, 820, 1280, 1920]) {
    const page = await browser.newPage({ viewport: { width, height: 900 } });
    await page.goto(`${server.origin}/?plain`);
    const holes = await page.evaluate(() => {
      const demos = document.querySelector(".new"), found = [];
      for (; demos.children.length > 3; demos.firstElementChild.remove()) {
        const right = demos.getBoundingClientRect().right, rows = new Map();
        for (const card of demos.children) {
          const box = card.getBoundingClientRect();
          rows.set(box.top, Math.max(rows.get(box.top) ?? 0, box.right));
        }
        if ([...rows.values()].some(end => right - end > 1)) found.push(demos.children.length);
      }
      return found;
    });
    assert.deepEqual(holes, [], `${width}: a row with a hole, at these numbers of demos`);
    await page.close();
  }
});
