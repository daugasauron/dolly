// The ladybird-browser image, as a person opens it: Ladybird's window is on the page at once, dark
// (its tab bar and toolbar), at its home page, fetched through the broker under the page's default HTTP
// policy. The internet's two sites it opens (slopshare.dev, the HTML Standard) are this test's own
// here, as are the rest. In the one window:
// - its bookmarks bar shows the image's nine favorites, and a click on the fifth, the first thing done,
//   shows its page (the owner's stale view: tasks/20261125-221211-stale-view);
// - Ctrl+T opens a second tab at the home page, Ctrl+1 and Ctrl+2 switch, Ctrl+W closes the second;
// - an address typed opens its page through a 302, whose target is fetched once, by the broker following
//   it; a click on its link the next; Alt+Left and Alt+Right go back and forward, Ctrl+= and Ctrl+0 zoom,
//   and the zoomed page stays drawn past the compositor's backing-store shrink, 3 s after;
// - loaded, the window draws nothing, a key in the address bar included;
// - a page's boxes, PNG and JPEG are drawn at their sizes; one whose script removes its body is drawn;
// - a page scrolled by the wheel, by a drag of its scrollbar and by End tells its script each time (the
//   compositor scrolls the first two, and the page must take their offsets);
// - a click on a video's big play symbol plays it.
// Ctrl+Q quits it and leaves a shell, its bookmarks the image's, and it starts again with its HTTP cache.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-app-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, redirectFetch, shellPrompt, snapshotDisplay } from "../../browser.mjs";

const page = (title, body, style = "") => `<!DOCTYPE html><title>${title}</title><body style="margin: 0; ${style}">${body}`;
const box = (width, height, colour, inner = "") => `<div style="width: ${width}px; height: ${height}px; background: ${colour}">${inner}</div>`;
const pages = {
  "slopshare/": page("Home", box(300, 100, "#f2d45c"), "background: #262626"),
  "whatwg/multipage/": page("Standard", box(300, 100, "#6495ed"), "background: #141414"),
  "v1/": page("First", `<a href="second.html" style="display: block; width: 600px; height: 200px; background: #e06010">next</a>`, "background: #2050c0"),
  "v1/second.html": page("Second", "", "background: #10a040"),
  "v1/bodyless.html": `<!DOCTYPE html><title>Bodyless</title><html style="background: #c02828"><body><script>document.body.remove();</script>`,
  "v1/video.html": page("Video", `<video controls src="shades.mp4" style="display: block; width: 600px; height: 300px"></video>`, "background: #404040"),
  // 60 bands of 200 px; the fixed box's colour says how far the script was told the page scrolled.
  "v1/scroll.html": page("Scroll", `<div id="mark" style="position: fixed; right: 40px; top: 0; width: 120px; height: 120px; background: rgb(200, 40, 40)"></div>
    ${Array.from({ length: 60 }, (_, band) => `<div style="height: 200px; background: ${band % 2 ? "#404040" : "#606060"}"></div>`).join("")}
    <script>
      addEventListener("scroll", () => {
        mark.style.background = scrollY >= 9000 ? "rgb(40, 160, 80)" : scrollY >= 3000 ? "rgb(40, 80, 200)" : scrollY > 0 ? "rgb(220, 200, 40)" : "rgb(200, 40, 40)";
      });
    </script>`),
};
// The page NetSurf draws too (demos/gtk-apps): two boxes, a PNG and a JPEG, each a colour of its own over white.
for (const name of ["page.html", "style.css", "green.png", "red.jpg"])
  pages[`pictures/${name}`] = await readFile(new URL(`../../wine/test/fixtures/netsurf/${name}`, import.meta.url));
const pictures = { blue: [[0x20, 0x40, 0xc0], 200 * 60], orange: [[0xf0, 0x80, 0x20], 200 * 60], PNG: [[0, 160, 64], 120 * 80], JPEG: [[0xd0, 0x20, 0x20], 120 * 80] };
// Three seconds of H.264, as the demos page's videos are: a dark grey, then after a second a light one.
pages["v1/shades.mp4"] = await readFile(new URL("fixtures/shades.mp4", import.meta.url));
const types = { css: "text/css", png: "image/png", jpg: "image/jpeg", mp4: "video/mp4" };
const requests = [];
const site = createServer((request, response) => {
  const name = new URL(request.url, "http://site").pathname.slice(1), headers = { "access-control-allow-origin": "*" };
  requests.push(name);
  if (name === "moved") response.writeHead(302, { ...headers, location: "/v1/" }).end();
  else if (name in pages) response.writeHead(200, { ...headers, "content-type": types[name.split(".").at(-1)] ?? "text/html" }).end(pages[name]);
  else response.writeHead(404, headers).end();
});
await new Promise(resolve => site.listen(0, "127.0.0.1", resolve));
const siteOrigin = `http://127.0.0.1:${site.address().port}`;

// The display's last frame: how many of its pixels are within 8 of each colour and their share, the mean
// brightness of its rows 20 and 65, which cross the tab bar and the toolbar, and a hash of the frame.
async function look(page, colours = []) {
  await snapshotDisplay(page);
  return page.evaluate(colours => {
    const canvas = globalThis.displaySnapshot, { width, height } = canvas;
    const data = canvas.getContext("2d").getImageData(0, 0, width, height).data;
    const counts = colours.map(() => 0);
    let hash = 0;
    for (let i = 0; i < data.length; i += 4) {
      hash = (hash * 31 + data[i] + data[i + 1] * 3 + data[i + 2] * 7) >>> 0;
      colours.forEach(([r, g, b], index) => {
        if (Math.abs(data[i] - r) <= 8 && Math.abs(data[i + 1] - g) <= 8 && Math.abs(data[i + 2] - b) <= 8) counts[index]++;
      });
    }
    const row = y => {
      let sum = 0;
      for (let x = 0; x < width; x++) sum += (data[(y * width + x) * 4] + data[(y * width + x) * 4 + 1] + data[(y * width + x) * 4 + 2]) / 3;
      return sum / Math.max(1, width);
    };
    return { counts, shares: counts.map(count => count / Math.max(1, width * height)), bar: height > 65 ? Math.max(row(20), row(65)) : 255, hash };
  }, colours);
}
async function until(page, colours, shown, what, timeout = 60_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const seen = await look(page, colours);
    if (shown(seen.shares, seen)) return seen;
    if (Date.now() > deadline) {
      await page.screenshot({ path: new URL("../../../build/ladybird-app-failure.png", import.meta.url).pathname });
      throw new Error(`the window never showed ${what}: ${JSON.stringify(seen)}; requests ${JSON.stringify(requests)}`);
    }
    await delay(100);
  }
}
// An idle window draws nothing: once its page has loaded (the address bar's progress gone), the
// display's frame stays the same for three seconds.
async function idle(page, what) {
  let last = (await look(page)).hash;
  for (let settled = 0, deadline = Date.now() + 60_000; settled < 6;) {
    await delay(500);
    const next = (await look(page)).hash;
    settled = next === last ? settled + 1 : 0;
    last = next;
    assert.ok(Date.now() < deadline, `the window kept drawing after ${what} had loaded`);
  }
}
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
// The scrollbar's thumb: the longest run of the frame's right edge that differs from the page beside it
// (an overlay, faint over the bands); null where there is none yet.
async function scrollbarThumb(page) {
  await snapshotDisplay(page);
  return page.evaluate(() => {
    const canvas = globalThis.displaySnapshot, { width, height } = canvas;
    const context = canvas.getContext("2d");
    const edge = context.getImageData(width - 5, 0, 1, height).data, beside = context.getImageData(width - 30, 0, 1, height).data;
    let best = null;
    for (let y = 120, start = -1; y <= height; y++) {
      const differs = y < height && Math.abs(edge[y * 4] - beside[y * 4]) + Math.abs(edge[y * 4 + 1] - beside[y * 4 + 1]) + Math.abs(edge[y * 4 + 2] - beside[y * 4 + 2]) > 20;
      if (differs && start < 0) start = y;
      if (!differs && start >= 0) {
        if (!best || y - start > best.length) best = { start, length: y - start };
        start = -1;
      }
    }
    return best && best.length >= 6 ? { x: width - 5, y: best.start + Math.round(best.length / 2) } : null;
  });
}
for (const browser of browsers) await demoTest("ladybird-browser", { image: "ladybird-browser", browser }, async ({ open }) => {
  requests.length = 0;
  const { page, prompt, run, start } = await open({ prompt: null, async setup(page) {
    await redirectFetch("https://slopshare.dev", `${siteOrigin}/slopshare`)(page);
    await redirectFetch("https://html.spec.whatwg.org", `${siteOrigin}/whatwg`)(page);
  } });
  const home = [[0x26, 0x26, 0x26], [0xf2, 0xd4, 0x5c]], atHome = ([ground, heading]) => ground > 0.5 && heading > 0.02;
  const { bar } = await until(page, home, atHome, "its home page", 120_000);
  assert.ok(bar < 80, `the tab bar or the toolbar is not dark: a row's mean brightness is ${bar}`);

  // The fifth bookmark, the HTML Standard, the first thing done, with the pointer left on the tab bar:
  // in place of the home page: a page drawn about once.
  const labels = await bookmarks(page);
  assert.equal(labels.length, 9, `the bookmarks bar shows ${labels.length} labels`);
  await page.mouse.click(...await framePoint(page, labels[4], 102));
  await page.mouse.move(...await framePoint(page, 700, 20));
  const standard = [[0x14, 0x14, 0x14], [0x64, 0x95, 0xed]];
  await until(page, standard, atHome, "the HTML Standard, after its bookmark");
  // Ctrl+T: a second tab, at the home page. Ctrl+1 shows the first, Ctrl+2 the second again, and Ctrl+W closes it.
  await page.keyboard.press("Control+t");
  await until(page, home, atHome, "the second tab's home page");
  await page.keyboard.press("Control+1");
  await until(page, standard, atHome, "the first tab again, after Ctrl+1");
  await page.keyboard.press("Control+2");
  await until(page, home, atHome, "the second tab again, after Ctrl+2");
  await page.keyboard.press("Control+w");
  await until(page, standard, atHome, "the first tab, after Ctrl+W closed the second");
  await idle(page, "the first tab");
  // A key in the address bar: a second later, the window draws nothing (no cursor fading in and out).
  await page.keyboard.press("Control+l");
  await page.keyboard.press("End");
  await page.keyboard.press("x");
  await delay(1000);
  await idle(page, "a key in the address bar");

  const typeAddress = async path => {
    await page.keyboard.press("Control+l");
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`${siteOrigin}/${path}\n`, { delay: 15 });
  };
  const blue = [[0x20, 0x50, 0xc0], [0xe0, 0x60, 0x10]], green = [[0x10, 0xa0, 0x40]];
  const first = ([ground, link]) => ground > 0.3 && link > 0.05, second = ([ground]) => ground > 0.5;
  requests.length = 0;
  await typeAddress("moved");  // Not a start of an address visited, which the bar would complete.
  await until(page, blue, first, "the typed address's page");
  await page.mouse.click(...await framePoint(page, 300, 150));
  await until(page, green, second, "the linked page");
  assert.deepEqual(requests.filter(name => name !== "favicon.ico"), ["moved", "v1/", "v1/second.html"]);
  await page.mouse.move(...await framePoint(page, 1000, 600));
  await page.keyboard.press("Alt+ArrowLeft");
  const before = await until(page, blue, first, "the page before, after Alt+Left");
  // The pointer rests on the link, whose address the window shows: a zoom under it must leave the page drawn too.
  await page.mouse.move(...await framePoint(page, 300, 150));
  await delay(1000);
  const larger = ([, link]) => link > before.shares[1] * 1.15;
  await page.keyboard.press("Control+Equal");
  await until(page, blue, larger, "a larger page, after Ctrl+=");
  await delay(3000);
  assert.ok(larger((await look(page, blue)).shares), "the larger page still drawn 3 s later");
  await page.mouse.move(...await framePoint(page, 1000, 600));
  await page.keyboard.press("Control+Digit0");
  await until(page, blue, ([, link]) => Math.abs(link - before.shares[1]) < before.shares[1] * 0.05, "the page's own size, after Ctrl+0");
  await page.keyboard.press("Alt+ArrowRight");
  await until(page, green, second, "the page after, after Alt+Right");

  await typeAddress("v1/bodyless.html");
  await until(page, [[0xc0, 0x28, 0x28]], second, "the page without a body", 15_000);
  await typeAddress("pictures/page.html");
  await until(page, Object.values(pictures).map(([colour]) => colour), (_, { counts }) =>
    Object.values(pictures).every(([, area], index) => counts[index] >= area * 0.99 && counts[index] <= area * 1.01), "the boxes and pictures at their sizes");

  const marks = [[200, 40, 40], [220, 200, 40], [40, 80, 200], [40, 160, 80]];
  const mark = index => shares => shares[index] > 0.008;
  await typeAddress("v1/scroll.html");
  await until(page, marks, mark(0), "the long page, at its top");
  // Loaded, its script's listener set: a wheel turned as the page first showed scrolled nothing (Firefox, four tests side by side).
  await idle(page, "the long page");
  await page.mouse.move(...await framePoint(page, 640, 400));
  await page.mouse.wheel(0, 800);
  await until(page, marks, mark(1), "the page's script told of the wheel's scroll");
  await page.mouse.move(...await framePoint(page, 1274, 400));
  let thumb;
  for (const deadline = Date.now() + 30_000; !(thumb = await scrollbarThumb(page)); await delay(100))
    assert.ok(Date.now() < deadline, "no scrollbar thumb at the frame's right edge");
  await delay(500);
  thumb = await scrollbarThumb(page) ?? thumb;
  await page.mouse.move(...await framePoint(page, thumb.x, thumb.y));
  await page.mouse.down();
  for (let step = 1; step <= 10; step++) await page.mouse.move(...await framePoint(page, thumb.x, thumb.y + step * 25));
  await page.mouse.up();
  await until(page, marks, shares => mark(2)(shares) || mark(3)(shares), "the page's script told of the scrollbar's drag");
  await page.mouse.move(...await framePoint(page, 640, 400));
  await page.keyboard.press("End");
  await until(page, marks, mark(3), "the page's script told of End's scroll");

  await typeAddress("v1/video.html");
  await until(page, [[0x40, 0x40, 0x40]], second, "the video's page");
  await idle(page, "the video's page");
  assert.ok((await look(page, [[0xd0, 0xd0, 0xd0]])).shares[0] < 0.05, "the video plays only once its symbol is pressed");
  // The page begins at row 115 or so: the video's middle, its controls' big play symbol.
  await page.mouse.click(...await framePoint(page, 300, 265));
  await until(page, [[0xd0, 0xd0, 0xd0]], ([light]) => light > 0.05, "the video's last second");

  // Ctrl+Q leaves a shell. Ladybird kept the image's bookmarks, nine sites, slopshare.dev first.
  await page.keyboard.press("Control+q");
  await prompt(shellPrompt);
  await run(`test "$(awk -F https '{ n -= 1 - NF; s = s $0 } END { print n, (index(s, "ladybird") > index(s, "slopshare")) }' ~/.config/Ladybird/Bookmarks.json)" = "9 1"`);
  start("ladybird > /tmp/ladybird-2.out 2>&1");
  await until(page, home, atHome, "its home page on a second start");
});
site.close();
