// The ladybird-browser image, as a person opens it: Ladybird's window is on the page at once, dark
// (its tab bar and toolbar), at its home page, slopshare.dev (the site's own dark ground and yellow
// heading), fetched through the broker under the page's default HTTP policy. Its bookmarks bar shows the
// image's nine favorites, and a click on the fifth, the first thing done, shows the HTML Standard (the owner's
// stale view: tasks/20261125-221211-stale-view). Ctrl+T opens a second tab at
// the home page; Ctrl+1 and Ctrl+2 switch between the two, and Ctrl+W closes the second. An address typed into
// its bar opens a page of this test's server, a click on its link the next one; Ladybird's own keys
// reach it through the page (Alt+Left and Alt+Right go back and forward, Ctrl+= and Ctrl+0 zoom,
// Ctrl+L takes the bar); and sites that send CORS headers, typed in, are fetched and drawn (each
// one's picture is kept in the evidence). Ctrl+Q quits it and leaves a shell, and its bookmarks are the
// image's. Before that, the big play symbol on slopshare.dev's demos page plays its video. Prints how
// long each took.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-app-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay } from "../../browser.mjs";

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

// The display's last frame: the share of its pixels within 8 of each colour, the mean brightness of its
// rows 20 and 65, which cross the tab bar and the toolbar, and a hash of the frame.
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
    const row = y => {
      let sum = 0;
      for (let x = 0; x < width; x++) sum += (data[(y * width + x) * 4] + data[(y * width + x) * 4 + 1] + data[(y * width + x) * 4 + 2]) / 3;
      return sum / Math.max(1, width);
    };
    let hash = 0;
    for (let i = 0; i < data.length; i += 4) hash = (hash * 31 + data[i] + data[i + 1] * 3 + data[i + 2] * 7) >>> 0;
    return { shares: counts.map(count => count / Math.max(1, width * height)), bar: height > 65 ? Math.max(row(20), row(65)) : 255, hash };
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
// The bookmarks bar's labels, left to right: the runs of light pixels 8 or more wide, apart by 12 or
// more, in the band between the toolbar and the page (rows 92 to 112), each one's middle.
async function bookmarks(page) {
  await snapshotDisplay(page);
  return page.evaluate(() => {
    const canvas = globalThis.displaySnapshot, { width } = canvas;
    const data = canvas.getContext("2d").getImageData(0, 92, width, 20).data;
    const light = Array.from({ length: width }, (_, x) => {
      for (let y = 0; y < 20; y++) {
        const i = (y * width + x) * 4;
        if (data[i] + data[i + 1] + data[i + 2] > 540) return true;
      }
      return false;
    });
    const labels = [];
    for (let x = 0, start = -1, gap = 0; x <= width; x++) {
      if (x < width && light[x]) {
        if (start < 0) start = x;
        gap = 0;
      } else if (start >= 0 && (++gap >= 12 || x === width)) {
        // A label's globe icon, 2 pixels light, is a run of its own.
        if (x - gap - start >= 8)
          labels.push(Math.round((start + x - gap) / 2));
        start = -1;
      }
    }
    return labels;
  });
}

for (const browser of browsers) await demoTest("ladybird-browser", { image: "ladybird-browser", timeout: 900_000, browser,
  server: { handle: serveSite } }, async ({ open, server }) => {
  await mkdir(evidence, { recursive: true });
  requests.length = 0;
  const responses = [];
  const started = performance.now();
  // The broker's fetches are the page's: the responses each site's requests got.
  const { page, prompt, run } = await open({ prompt: null, setup: page => page.on("response", response => responses.push([response.url(), response.status()])) });
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000, polling: 100 });
  const window = performance.now();
  // slopshare.dev: its ground over most of the frame and its yellow heading, under a dark bar.
  const home = await until(page, [[0x26, 0x26, 0x26], [0xf2, 0xd4, 0x5c]], ([ground, heading]) => ground > 0.5 && heading > 0.0005,
    "slopshare.dev", 300_000);
  const loaded = performance.now();
  assert.ok(home.bar < 80, `the tab bar or the toolbar is not dark: a row's mean brightness is ${home.bar}`);
  assert.ok(responses.some(([url, status]) => url.startsWith("https://slopshare.dev/") && status === 200), JSON.stringify(responses));
  await page.screenshot({ path: `${evidence}${browser}-home.png` });

  // An address typed into the bar, after Ctrl+L.
  const typeAddress = async address => {
    await page.keyboard.press("Control+l");
    await delay(300);
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`${address}\n`, { delay: 15 });
  };
  // The bookmarks bar: the image's nine favorites. The fifth, the HTML Standard, the first thing done, with the
  // pointer left on the tab bar: in place of the home page's ground and heading, the standard's darker ground
  // (Ladybird prefers dark) and its blue links, which Ladybird's page for a failed load lacks: a page drawn
  // about once.
  const labels = await bookmarks(page);
  assert.equal(labels.length, 9, `the bookmarks bar shows ${labels.length} labels`);
  await page.mouse.click(...await framePoint(page, labels[4], 102));
  await page.mouse.move(...await framePoint(page, 700, 20));
  const slopshare = [[0x26, 0x26, 0x26], [0xf2, 0xd4, 0x5c]];
  await until(page, [...slopshare, [0x14, 0x14, 0x14], [0x64, 0x95, 0xed]],
    ([ground, heading, standard, links]) => ground < 0.3 && heading < 0.0005 && standard > 0.5 && links > 0.003,
    "the HTML Standard, after its bookmark", 60_000);
  assert.ok(responses.some(([url, status]) => url === "https://html.spec.whatwg.org/multipage/" && status === 200),
    JSON.stringify(responses.slice(-5)));
  // Ctrl+T: a second tab, at the home page. Ctrl+1 shows the first, Ctrl+2 the second again, and Ctrl+W closes it.
  await page.keyboard.press("Control+t");
  await until(page, slopshare, ([ground, heading]) => ground > 0.5 && heading > 0.0005, "the second tab's home page", 120_000);
  await page.keyboard.press("Control+1");
  await until(page, slopshare, ([ground]) => ground < 0.3, "the first tab again, after Ctrl+1");
  await page.keyboard.press("Control+2");
  await until(page, slopshare, ([ground]) => ground > 0.5, "the second tab again, after Ctrl+2");
  await page.keyboard.press("Control+w");
  await until(page, slopshare, ([ground]) => ground < 0.3, "the first tab, after Ctrl+W closed the second");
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
  // Alt+Right forward. The pointer rests on the link, whose address the window shows: a zoom under it
  // must leave the page drawn too.
  await page.mouse.move(...await framePoint(page, 1000, 600));
  await page.keyboard.press("Alt+ArrowLeft");
  const before = await until(page, blue, ([ground, link]) => ground > 0.3 && link > 0.05, "the page before, after Alt+Left");
  await page.mouse.move(...await framePoint(page, 300, 150));
  await delay(1000);
  // A zoom key: the page at its new size, and still drawn so 3 s later.
  const zoom = async (key, sized, what) => {
    await page.keyboard.press(key);
    await until(page, blue, sized, what);
    await delay(3000);
    const { shares } = await look(page, blue);
    assert.ok(sized(shares), `${what}, 3 s later: ${JSON.stringify(shares)}`);
  };
  await zoom("Control+Equal", ([, link]) => link > before.shares[1] * 1.15, "a larger page, after Ctrl+=");
  await page.mouse.move(...await framePoint(page, 1000, 600));
  await zoom("Control+Digit0", ([, link]) => Math.abs(link - before.shares[1]) < before.shares[1] * 0.05, "the page's own size, after Ctrl+0");
  await page.keyboard.press("Alt+ArrowRight");
  await until(page, green, ([ground]) => ground > 0.5, "the page after, after Alt+Right");

  const drawn = {};
  for (const site of sites) {
    since = performance.now();
    await typeAddress(site);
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
  // The demos page: its first video's big play symbol plays it, its frames fetched and changing.
  await typeAddress("https://slopshare.dev/v0.1.8/agents/");
  await until(page, green, ([ground]) => ground < 0.01, "the demos page", 180_000);
  await delay(10_000);
  const video = () => responses.some(([url]) => /\.(mp4|webm)(\?|$)/.test(url));
  assert.ok(!video(), "a video was fetched before its play symbol was pressed");
  await page.mouse.click(...await framePoint(page, 326, 450));
  for (const deadline = Date.now() + 120_000; !video(); await delay(250))
    assert.ok(Date.now() < deadline, `the video was not fetched: ${JSON.stringify(responses.slice(-5))}`);
  // The picture, above the controls (the video's box from 30, 300 to 620, 570), changes after 20 s and
  // after 20 s more, and is not black.
  const picture = async () => {
    await snapshotDisplay(page);
    return page.evaluate(() => {
      const data = globalThis.displaySnapshot.getContext("2d").getImageData(30, 300, 590, 270).data;
      let hash = 0, lit = 0;
      for (let i = 0; i < data.length; i += 4) {
        hash = (hash * 31 + data[i] + data[i + 1] * 3 + data[i + 2] * 7) >>> 0;
        if (data[i] + data[i + 1] + data[i + 2] > 60) lit++;
      }
      return { hash, lit: lit / (data.length / 4) };
    });
  };
  let shown = await picture();
  for (const wait of [20_000, 20_000]) {
    await delay(wait);
    const next = await picture();
    assert.ok(next.hash !== shown.hash && next.lit > 0.2, `the video's picture after ${wait / 1000} s more: ${JSON.stringify(next)}`);
    shown = next;
  }
  await page.screenshot({ path: `${evidence}${browser}-video.png` });
  // Ctrl+Q quits Ladybird and leaves a shell. Ladybird kept the image's bookmarks, nine sites, slopshare.dev first.
  await page.keyboard.press("Control+q");
  await prompt(shellPrompt);
  await run(`test "$(awk -F https '{ n -= 1 - NF; s = s $0 } END { print n, (index(s, "ladybird") > index(s, "slopshare")) }' ~/.config/Ladybird/Bookmarks.json)" = "9 1"`);
  console.log(`ladybird-browser ${browser}: the window ${((window - started) / 1000).toFixed(1)}s after navigation, ` +
    `slopshare.dev drawn ${((loaded - window) / 1000).toFixed(1)}s after it; a typed address ${typed}s, a link ${clicked}s; ` +
    Object.entries(drawn).map(([site, time]) => `${site} ${time}s`).join(", "));
});
