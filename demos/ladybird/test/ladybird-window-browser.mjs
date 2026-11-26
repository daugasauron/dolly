// Ladybird as the owner uses it, under the page's default HTTP policy: `amy install ladybird`, then
// `ladybird https://slopshare.dev` opens the site in its window on the page, which is dark (the header
// bar, and the site's own dark page with its yellow heading): slopshare.dev answers 302, which the
// broker follows and the RequestServer reports to LibWeb as a redirect, so its relative URLs resolve under
// its target. A second after a key in the address bar, the window draws nothing. Then three sites that
// send CORS headers, each address typed into the bar. Then the address of a site of
// this test's own (another origin than the page's, with CORS headers), typed into the bar, opens it
// through its 302, as slopshare.dev's; and a click on its link opens the next. Each request to the
// site is noted: the target of a redirect is fetched once, by the broker following it, and LibWeb's
// request for it is answered with that response; Ctrl+= zooms it, and it stays drawn. Once a page has
// loaded, the window draws nothing for five seconds. A page whose stylesheet never comes is drawn once
// its render-blocking times out (30 s), and one whose script removes its body at once; before, the window
// kept the page before them. Ctrl+Q ends Ladybird, and a second start opens slopshare.dev again from its
// HTTP cache.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-window-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const requests = [];
const pages = {
  "": null,
  "v1/": `<!DOCTYPE html><title>First</title><body style="margin: 0; background: #2050c0">
    <a href="second.html" style="display: block; width: 600px; height: 200px; background: #e06010">next</a>`,
  "v1/second.html": `<!DOCTYPE html><title>Second</title><body style="margin: 0; background: #10a040">`,
  "v1/long.html": `<!DOCTYPE html><title>Long</title><body>${Array.from({ length: 400 }, (_, line) => `<p>Line ${line + 1} of a long page.</p>`).join("\n")}`,
  // Render-blocked: a stylesheet answered never (v1/held.css), and a body its script removes.
  "v1/held.html": `<!DOCTYPE html><title>Held</title><link rel="stylesheet" href="held.css"><body style="margin: 0; background: #c02828">`,
  "v1/bodyless.html": `<!DOCTYPE html><title>Bodyless</title><html style="background: #c02828"><body><script>document.body.remove();</script>`,
};
const held = [];
const site = createServer((request, response) => {
  const name = new URL(request.url, "http://site").pathname.slice(1);
  if (name === "v1/held.css") return held.push(response);
  if (!(name in pages)) return response.writeHead(404, { "access-control-allow-origin": "*" }).end();
  requests.push(`${request.method} ${name || "/"}`);
  if (pages[name] === null) response.writeHead(302, { location: "/v1/", "access-control-allow-origin": "*" }).end();
  else response.writeHead(200, { "content-type": "text/html", "access-control-allow-origin": "*" }).end(pages[name]);
});
await new Promise(resolve => site.listen(0, "127.0.0.1", resolve));
const siteOrigin = `http://127.0.0.1:${site.address().port}`;

// The display's last frame: the share of its pixels within 8 of each colour, then that of the lesser of
// its light and dark ones below the header bar (a page's text, on a dark background or a light one), the
// mean brightness of its row 20, which crosses the bar, and a hash of the frame.
async function look(page, colours) {
  await snapshotDisplay(page);
  return page.evaluate(colours => {
    const canvas = globalThis.displaySnapshot, { width, height } = canvas;
    const data = canvas.getContext("2d").getImageData(0, 0, width, height).data;
    const counts = colours.map(() => 0);
    for (let i = 0; i < data.length; i += 4) {
      colours.forEach(([r, g, b], index) => {
        if (Math.abs(data[i] - r) <= 8 && Math.abs(data[i + 1] - g) <= 8 && Math.abs(data[i + 2] - b) <= 8) counts[index]++;
      });
    }
    let bar = 0, ink = 0, hash = 0;
    for (let i = 0; i < data.length; i += 4) hash = (hash * 31 + data[i] + data[i + 1] * 3 + data[i + 2] * 7) >>> 0;
    for (let x = 0; x < width && height > 20; x++) bar += (data[(20 * width + x) * 4] + data[(20 * width + x) * 4 + 1] + data[(20 * width + x) * 4 + 2]) / 3;
    let light = 0;
    for (let i = 60 * width * 4; i < data.length; i += 4) {
      const sum = data[i] + data[i + 1] + data[i + 2];
      if (sum < 300) ink++;
      else if (sum > 480) light++;
    }
    // Text: some of the content's pixels light and some dark, whichever its background.
    ink = Math.min(ink, light);
    const shares = counts.map(count => count / Math.max(1, width * height));
    return { shares: [...shares, ink / Math.max(1, width * height)], bar: bar / Math.max(1, width), hash };
  }, colours);
}
// An idle window draws nothing: once its page has loaded (the address bar's progress gone), the
// display's frame stays the same for five seconds. Its hash.
async function idle(page, what) {
  let last = (await look(page, [])).hash;
  for (let settled = 0, deadline = Date.now() + 60_000; settled < 10; ) {
    await delay(500);
    const next = (await look(page, [])).hash;
    settled = next === last ? settled + 1 : 0;
    last = next;
    assert.ok(Date.now() < deadline, `the window kept drawing after ${what} had loaded`);
  }
  return last;
}
async function until(page, colours, shown, what, timeout = 120_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const seen = await look(page, colours);
    if (shown(seen.shares, seen)) return seen;
    if (Date.now() > deadline) {
      await page.screenshot({ path: new URL("../../../build/ladybird-window-failure.png", import.meta.url).pathname });
      throw new Error(`the window never showed ${what}: ${JSON.stringify(seen)}; requests ${JSON.stringify(requests)}`);
    }
    await delay(250);
  }
}

for (const browser of browsers) await demoTest("ladybird window", { image: "default", timeout: 900_000, browser }, async ({ open }) => {
  requests.length = 0;
  const { page, run, start } = await open();
  // The broker's fetches are the page's: each one's URL and status.
  const fetched = [];
  page.on("requestfinished", async request => fetched.push(`${(await request.response())?.status()} ${request.url()}`));
  await run("amy install ladybird > /tmp/amy-ladybird 2>&1");
  const ladybird = start("ladybird https://slopshare.dev > /tmp/ladybird.out 2>&1");
  // slopshare.dev: its #262626 over most of the frame and its yellow heading, under a dark bar; the
  // document is the redirect's target, so its relative URLs are under it.
  const site = await until(page, [[0x26, 0x26, 0x26], [0xf2, 0xd4, 0x5c]], ([background, heading]) => background > 0.5 && heading > 0.0005,
    "slopshare.dev", 240_000);
  assert.ok(site.bar < 80, `the header bar is not dark: its row's mean brightness is ${site.bar}`);
  assert.ok(fetched.includes("200 https://slopshare.dev/v0.1.8/site/icon.svg"), fetched.join("\n"));
  assert.ok(!fetched.some(line => line.startsWith("404 https://slopshare.dev/site/")), fetched.join("\n"));

  // Sites that send CORS headers, each address typed into the bar: the document fetched, and its text
  // shown in place of the last page.
  await idle(page, "slopshare.dev");

  // A key in the address bar: a second later, the window draws nothing (no cursor fading in and out).
  await page.keyboard.press("Control+l");
  await page.keyboard.press("End");
  await page.keyboard.press("x");
  await delay(1000);
  let shownBefore = (await look(page, [])).hash;
  for (let sample = 0; sample < 12; sample++) {
    await delay(250);
    assert.equal((await look(page, [])).hash, shownBefore, "the window drew again after a key in the address bar");
  }
  for (const address of ["https://danluu.com/", "https://lite.cnn.com/", "https://karpathy.github.io/"]) {
    await page.keyboard.press("Control+l");
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`${address}\n`, { delay: 15 });
    for (const deadline = Date.now() + 120_000; !fetched.includes(`200 ${address}`); await delay(250))
      assert.ok(Date.now() < deadline, `${address} was not fetched:\n${fetched.join("\n")}`);
    await until(page, [], ([ink], { hash }) => ink > 0.002 && hash !== shownBefore, `${address}'s text`);
    shownBefore = await idle(page, address);
  }

  // The address typed into the bar: the server's page through its 302.
  await page.keyboard.press("Control+l");
  await page.keyboard.press("Control+a");
  await page.keyboard.type(`${siteOrigin}/\n`, { delay: 15 });
  const first = await until(page, [[0x20, 0x50, 0xc0], [0xe0, 0x60, 0x10]], ([background, link]) => background > 0.3 && link > 0.05,
    "the typed address's page");
  assert.ok(first.bar < 80);
  assert.deepEqual(requests, ["GET /", "GET v1/"]);

  // A click on its link.
  await page.mouse.click(...await framePoint(page, 300, 150));
  await until(page, [[0x10, 0xa0, 0x40]], ([background]) => background > 0.5, "the linked page");
  await idle(page, "the linked page");
  assert.deepEqual(requests, ["GET /", "GET v1/", "GET v1/second.html"]);

  // Ctrl+=: the zoomed page stays drawn past the compositor's backing-store shrink, 3 s after.
  await page.keyboard.press("Control+Equal");
  await delay(5000);
  await until(page, [[0x10, 0xa0, 0x40]], ([background]) => background > 0.5, "the zoomed page", 5_000);
  await page.keyboard.press("Control+Digit0");

  // A page of 400 lines.
  await page.keyboard.press("Control+l");
  await page.keyboard.press("Control+a");
  await page.keyboard.type(`${siteOrigin}/v1/long.html\n`, { delay: 15 });
  await until(page, [], ([ink]) => ink > 0.002, "the long page");
  await idle(page, "the long page");

  // Render-blocked pages: drawn once their stylesheet's wait times out, or at once when their body is removed.
  const red = [[0xc0, 0x28, 0x28]];
  for (const [name, timeout] of [["held", 45_000], ["bodyless", 15_000]]) {
    await page.keyboard.press("Control+l");
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`${siteOrigin}/v1/second.html\n`, { delay: 15 });
    await until(page, [[0x10, 0xa0, 0x40]], ([background]) => background > 0.5, "the green page again");
    await page.keyboard.press("Control+l");
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`${siteOrigin}/v1/${name}.html\n`, { delay: 15 });
    await until(page, red, ([background]) => background > 0.5, `the ${name} page`, timeout);
  }

  // Ctrl+Q, and a second start with the HTTP cache holding slopshare.dev's pages: they come from it.
  await page.keyboard.press("Control+q");
  await Promise.race([ladybird.done, delay(20_000)]);
  assert.equal(ladybird.status, 0, "Ladybird did not end with Ctrl+Q");
  start("ladybird https://slopshare.dev > /tmp/ladybird-2.out 2>&1");
  await until(page, [[0x26, 0x26, 0x26], [0xf2, 0xd4, 0x5c]], ([background, heading]) => background > 0.5 && heading > 0.0005,
    "slopshare.dev on a second start", 120_000);
});
for (const response of held) response.destroy();
site.close();
