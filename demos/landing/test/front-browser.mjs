// slopshare.dev's front page in HTML (?plain) as the domain's packaging makes it (scripts/package-domain.mjs), served
// at the checkout's root: every link of it is answered, each program it names by a fragment is one
// that is started there, and each image it opens in a window starts there, one after the other, and
// is closed again by Back, the page's address and place unchanged. Images this checkout does not
// know or has not built are named and passed over.
// Usage: node demos/landing/test/front-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { extname } from "node:path";
import { documentsPage, frontPage, imagesPage, PROGRAM_IMAGE } from "../../../scripts/package-domain.mjs";
import { mimeTypes, siteContentSecurityPolicy } from "../../../scripts/serve.mjs";
import { browserTest } from "../../../test/browser.mjs";

const project = new URL("../../..", import.meta.url), domain = new URL("sites/slopshare.dev/", project);
const read = path => readFile(new URL(path, project), "utf8");
const known = JSON.parse(await read("dist/dolly-images.json")).images.map(({ image }) => image);
let packsHeld; // while a start is held: a promise its packs wait for
async function handle(request, response, path, headers) {
  if (packsHeld && path.endsWith(".snapshot.gz")) await packsHeld;
  const page = path === "" ? frontPage(await readFile(new URL("index.html", domain), "utf8"), known)
    : path === "/agents" ? await readFile(new URL("agents/index.html", domain))
    : path === "/images" ? imagesPage(await read("index.html"))
    : path === "/docs" ? documentsPage(await read("menu.html"), await read("README.md"), "0.0.0")
    : /^\/front\/[\w-]+\.\w+$/.test(path) ? await readFile(new URL(path.slice(1), domain)) : undefined;
  if (page === undefined) return false;
  response.writeHead(200, { ...headers, "content-type": mimeTypes.get(extname(path)) ?? (path.startsWith("/front/") ? "image/webp" : "text/html; charset=utf-8") });
  response.end(request.method === "HEAD" ? undefined : page);
  return true;
}
const programs = new Set([await read("demos/cher/Dollyfile-cher-apps"), await read("demos/program/Dollyfile-program")]
  .flatMap(recipe => [...recipe.matchAll(/^    ["']?([a-z0-9-]+)\|/gm)].map(([, name]) => name)));

await browserTest("the front page's links", { image: null, timeout: 1_800_000,
  server: { handle, responseHeaders: { "content-security-policy": siteContentSecurityPolicy } } }, async ({ name, browser, server }) => {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.goto(`${server.origin}/?plain`);
  await page.waitForFunction(() => document.querySelector('link[href$="windows.css"]')?.sheet);
  const links = await page.locator("a").evaluateAll(anchors => anchors.map(({ href, dataset }) => ({ href, inWindow: dataset.window !== undefined })));
  const built = image => existsSync(new URL(`dist/dolly-${image}-system-snapshot.json`, project));
  const opening = new Map(), absent = new Set();
  for (const { href, inWindow } of links) {
    const url = new URL(href);
    if (url.origin !== server.origin) { assert.equal(url.protocol, "https:", href); continue; }
    if (url.pathname === "/") { assert.ok(await page.evaluate(id => document.getElementById(id), url.hash.slice(1)), `${href} is nowhere on the page`); continue; }
    const image = url.pathname.slice(1, -1);
    if (url.hash) assert.ok(image === PROGRAM_IMAGE && programs.has(url.hash.slice(1)), `${href} names no program that is started`);
    if (inWindow && !built(image)) { absent.add(image); continue; }
    assert.equal((await page.request.get(href)).status(), 200, href);
    if (inWindow && !opening.has(image)) opening.set(image, href);
  }
  if (absent.size) console.log(`${name}: not built here: ${[...absent].join(", ")}`);
  assert.ok(opening.size, "no image of the front page is built here");
  const address = page.url();
  for (const [image, href] of opening) {
    const link = page.locator(`a[data-window][href="${await page.locator("a[data-window]").evaluateAll((all, href) => all.find(link => link.href === href).getAttribute("href"), href)}"]`).first();
    await link.scrollIntoViewIfNeeded();
    const place = await page.evaluate(() => scrollY), began = Date.now();
    await link.click();
    const frame = await (await page.locator(".dolly-window iframe").elementHandle()).contentFrame();
    await frame.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
    assert.equal(await frame.evaluate(() => document.documentElement.dataset.dollyStatus), "ready", image);
    console.log(`${name}: ${image} in ${((Date.now() - began) / 1000).toFixed(1)} s`);
    // A press in a program that holds the lease takes no step of the history: one Back still closes the window.
    if (image === "cher") {
      await frame.waitForFunction(() => globalThis.__dolly?.inputTransport?.leased(), null, { timeout: 60_000 });
      const steps = await page.evaluate(() => history.length);
      await page.locator(".dolly-window iframe").click({ position: { x: 300, y: 200 } });
      assert.equal(await page.evaluate(() => history.length), steps, "a press in the frame is no step");
    }
    // An image that asks before it is left is closed by the window's own question.
    await page.evaluate(() => history.back());
    const asked = page.getByRole("button", { name: "Close without saving", exact: true });
    await page.waitForFunction(() => !document.querySelector(".dolly-window") || document.querySelector(".dolly-window p[role=alert]"));
    if (await asked.count()) await asked.click();
    await page.waitForFunction(() => !document.querySelector(".dolly-window"));
    assert.deepEqual([page.url(), await page.evaluate(() => scrollY)], [address, place], image);
  }
  await page.close();
  // A start whose packs never come, in a browser that keeps none: the card says so, and after two minutes (the page's clock
  // is put on) it offers another try, which starts the image anew.
  const context = await browser.newContext({ viewport: { width: 1280, height: 800 } }), held = await context.newPage();
  const later = by => held.evaluate(by => { const now = performance.now.bind(performance); performance.now = () => now() + by; }, by);
  const inside = tell => held.waitForFunction(tell, null, { timeout: 180_000 });
  const release = Promise.withResolvers();
  packsHeld = release.promise;
  await held.goto(`${server.origin}/?plain`);
  await held.waitForFunction(() => document.querySelector('link[href$="windows.css"]')?.sheet);
  await held.locator('a.card[href="./default/"]').click();
  await inside(() => document.querySelector(".dolly-window iframe")?.contentDocument?.querySelector("#bootstrap-log")?.textContent.includes("loading precompiled userspace snapshot"));
  const card = held.locator(".dolly-window .still");
  await later(16_000);
  await card.getByText("Still loading").waitFor();
  assert.equal(await card.getByRole("button").count(), 0);
  await later(105_000);
  await card.getByRole("button", { name: "Try again" }).waitFor();
  assert.equal(await held.evaluate(() => { const { contentWindow } = document.querySelector(".dolly-window iframe"); contentWindow.first = true; return contentWindow.document.documentElement.dataset.dollyStatus; }), "loading");
  packsHeld = undefined;
  await card.getByRole("button", { name: "Try again" }).click();
  await inside(() => { const { first, document: page } = document.querySelector(".dolly-window iframe").contentWindow; return !first && page.documentElement?.dataset.dollyStatus === "ready"; });
  await card.waitFor({ state: "detached" });
  release.resolve();
  await context.close();
});
