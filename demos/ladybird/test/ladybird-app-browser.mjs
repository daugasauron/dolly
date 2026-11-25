// The ladybird-browser image, as a person opens it: Ladybird's window is on the page at once, dark
// (libadwaita's header bar), at its home page, slopshare.dev (the site's own dark ground and yellow
// heading), fetched through the broker under the page's default HTTP policy. An address typed into
// its bar opens a page of this test's server, a click on its link the next one; Ladybird's own keys
// reach it through the page (Alt+Left and Alt+Right go back and forward, Ctrl+= and Ctrl+0 zoom,
// Ctrl+L takes the bar); and sites that send CORS headers, typed in, are fetched and drawn (each
// one's picture is kept in the evidence). Prints how long each took.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-app-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/ladybird-app-evidence/", import.meta.url).pathname;
const requests = [];
const pages = {
  "first.html": `<!DOCTYPE html><title>First</title><body style="margin: 0; background: #2050c0">
    <a href="second.html" style="display: block; width: 600px; height: 200px; background: #e06010">next</a>`,
  "second.html": `<!DOCTYPE html><title>Second</title><body style="margin: 0; background: #10a040">`,
};
async function serveSite(request, response, path, headers) {
  const [, name] = path.match(/^\/fixture\/ladybird-app\/(.*)$/) ?? [];
  if (!(name in pages)) return false;
  requests.push(name);
  response.writeHead(200, { ...headers, "content-type": "text/html", "access-control-allow-origin": "*" });
  response.end(pages[name]);
  return true;
}
// Sites that answer a CORS fetch (the task's list).
const sites = ["https://danluu.com/", "https://lite.cnn.com/", "https://react.dev/"];

// The display's last frame: the share of its pixels within 8 of each colour, and the mean brightness
// of its row 20, which crosses the header bar.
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
    let bar = 0;
    for (let x = 0; x < width; x++) bar += (data[(20 * width + x) * 4] + data[(20 * width + x) * 4 + 1] + data[(20 * width + x) * 4 + 2]) / 3;
    return { shares: counts.map(count => count / Math.max(1, width * height)), bar: bar / Math.max(1, width) };
  }, colours);
}
async function until(page, colours, shown, what, timeout = 120_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const seen = await look(page, colours);
    if (shown(seen.shares)) return seen;
    if (Date.now() > deadline) {
      await page.screenshot({ path: `${evidence}failed.png` });
      throw new Error(`the window never showed ${what}: ${JSON.stringify(seen)}`);
    }
    await delay(100);
  }
}
const seconds = since => ((performance.now() - since) / 1000).toFixed(1);

for (const browser of browsers) await demoTest("ladybird-browser", { image: "ladybird-browser", timeout: 900_000, browser,
  server: { handle: serveSite } }, async ({ open, server }) => {
  await mkdir(evidence, { recursive: true });
  requests.length = 0;
  const responses = [];
  const started = performance.now();
  // The broker's fetches are the page's: the responses each site's requests got.
  const { page } = await open({ prompt: null, setup: page => page.on("response", response => responses.push([response.url(), response.status()])) });
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000, polling: 100 });
  const window = performance.now();
  // slopshare.dev: its ground over most of the frame and its yellow heading, under a dark bar.
  const home = await until(page, [[0x26, 0x26, 0x26], [0xf2, 0xd4, 0x5c]], ([ground, heading]) => ground > 0.5 && heading > 0.0005,
    "slopshare.dev", 300_000);
  const loaded = performance.now();
  assert.ok(home.bar < 80, `the header bar is not dark: its row's mean brightness is ${home.bar}`);
  assert.ok(responses.some(([url, status]) => url.startsWith("https://slopshare.dev/") && status === 200), JSON.stringify(responses));
  await page.screenshot({ path: `${evidence}${browser}-home.png` });

  // An address typed into the bar, after a click on it or Ctrl+L.
  const typeAddress = async (address, key) => {
    if (key) await page.keyboard.press(key);
    else await page.mouse.click(...await framePoint(page, 640, 22));
    await delay(300);
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`${address}\n`, { delay: 15 });
  };
  let since = performance.now();
  await typeAddress(`${server.origin}/fixture/ladybird-app/first.html`);
  const blue = [[0x20, 0x50, 0xc0], [0xe0, 0x60, 0x10]], green = [[0x10, 0xa0, 0x40]];
  const first = await until(page, blue, ([ground, link]) => ground > 0.3 && link > 0.05, "the typed address's page");
  const typed = seconds(since);
  assert.ok(first.bar < 80);
  // A click on its link.
  since = performance.now();
  await page.mouse.click(...await framePoint(page, 300, 150));
  await until(page, green, ([ground]) => ground > 0.5, "the linked page");
  const clicked = seconds(since);
  assert.deepEqual(requests, ["first.html", "second.html"]);
  // Ladybird's own keys reach it through the page: Alt+Left goes back, Ctrl+= zooms in, Ctrl+0 back,
  // Alt+Right forward. A known failure, Ladybird's: Ctrl+= zooms the page, then may leave it blank until
  // a navigation repaints it; with the link's tooltip up it does so each time on the page (reproduced
  // on X too, in both browsers). The pointer rests on the link until its tooltip shows, so the case is
  // the same each run; while the page goes blank the test says so and goes on (Alt+Right repaints it).
  await page.mouse.move(...await framePoint(page, 1000, 600));
  await page.keyboard.press("Alt+ArrowLeft");
  const back = await until(page, blue, ([ground, link]) => ground > 0.3 && link > 0.05, "the page before, after Alt+Left");
  await page.mouse.move(...await framePoint(page, 300, 150));
  await until(page, blue, ([, link]) => link < back.shares[1] * 0.97, "the link's tooltip");
  // A zoom key: the page at its new size, or blank (said, and the rest of the zoom left out).
  const zoom = async (key, sized, what) => {
    await page.keyboard.press(key);
    await until(page, blue, shares => sized(shares) || shares[0] < 0.3, `${what}, or a blank page`);
    await delay(3000);
    const { shares } = await look(page, blue);
    if (shares[0] < 0.3) console.log(`ladybird-browser ${browser}: KNOWN FAILURE: ${key} left the page blank`);
    else assert.ok(sized(shares), `${what}: ${JSON.stringify(shares)}`);
    return shares[0] >= 0.3;
  };
  if (await zoom("Control+Equal", ([, link]) => link > back.shares[1] * 1.15, "a larger page, after Ctrl+=")) {
    await page.mouse.move(...await framePoint(page, 1000, 600));
    await zoom("Control+Digit0", ([, link]) => Math.abs(link - back.shares[1]) < back.shares[1] * 0.05, "the page's own size, after Ctrl+0");
  } else await page.keyboard.press("Control+Digit0");
  await page.keyboard.press("Alt+ArrowRight");
  await until(page, green, ([ground]) => ground > 0.5, "the page after, after Alt+Right");

  const drawn = {};
  for (const site of sites) {
    since = performance.now();
    await typeAddress(site, "Control+l");
    // Fetched, and the frame is no longer the green page before it.
    await until(page, green, ([ground]) => ground < 0.01, site, 180_000);
    drawn[site] = seconds(since);
    assert.ok(responses.some(([url, status]) => url.startsWith(site) && status === 200), `${site}: ${JSON.stringify(responses.filter(([url]) => url.startsWith(site)))}`);
    await delay(3000);
    await page.screenshot({ path: `${evidence}${browser}-${new URL(site).hostname}.png` });
    // Back to the green page, so that the next site's frame is told from it.
    await typeAddress(`${server.origin}/fixture/ladybird-app/second.html`);
    await until(page, green, ([ground]) => ground > 0.5, "the green page again");
  }
  console.log(`ladybird-browser ${browser}: the window ${((window - started) / 1000).toFixed(1)}s after navigation, ` +
    `slopshare.dev drawn ${((loaded - window) / 1000).toFixed(1)}s after it; a typed address ${typed}s, a link ${clicked}s; ` +
    Object.entries(drawn).map(([site, time]) => `${site} ${time}s`).join(", "));
});
