// A crawl of sites that send CORS headers (the list of 20261124-220902-ladybird-app), in Ladybird as a
// person drives it: each site typed into the address bar and drawn; scrolled by the wheel, Page Down,
// End and Home; clicked at three points of the page; a link followed from the keyboard (Tab, Enter),
// then back and forward; Ctrl+F and text typed into the page; zoomed in, out and back; resized. At the
// end a second tab opens and closes, and Ladybird quits and starts again. On the page (the
// ladybird-browser image) and on X (the desktop image).
// A crash is a trap the page's console prints, or on the page Ladybird's window gone: the crawl keeps
// the site, the step, the console's lines and the terminal's last ones, starts Ladybird again and
// goes on. It fails if there was one.
// Usage: [DOLLY_BROWSER=firefox] [WHERE=page|x] [SITES=url,url] node demos/ladybird/test/ladybird-crawl-browser.mjs
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint, snapshotDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/ladybird-crawl-evidence/", import.meta.url).pathname;
const sites = process.env.SITES?.split(",") ?? [
  "https://slopshare.dev/", "https://danluu.com/", "https://karpathy.github.io/", "https://lilianweng.github.io/",
  "https://lite.cnn.com/", "https://choosealicense.com/", "https://hypermedia.systems/", "https://ladybird.org/",
  "https://tc39.es/", "https://www.w3.org/", "https://react.dev/", "https://nextjs.org/", "https://bun.sh/",
  "https://www.typescriptlang.org/", "https://rust-lang.org/", "https://git-scm.com/", "https://htmx.org/",
  "https://getbootstrap.com/", "https://brew.sh/", "https://jekyllrb.com/", "https://docs.github.com/en",
  "https://pages.github.com/", "https://en.wikipedia.org/api/rest_v1/page/html/Ladybird_(web_browser)",
];
const places = process.env.WHERE ? [process.env.WHERE] : ["page", "x"];
// What the page's console prints when a process traps or fails.
const trap = /unreachable|RuntimeError|VERIFICATION FAILED|ASSERTION FAILED|process \d+ failed|out of memory|panic/i;
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ":": "Semicolon", "_": "Minus", "(": "Digit9", ")": "Digit0" };

// A sample of the frame's pixels, to tell when it stops changing.
async function frameSample(page) {
  await snapshotDisplay(page);
  return page.evaluate(() => {
    const canvas = globalThis.displaySnapshot, { width, height } = canvas;
    const data = canvas.getContext("2d").getImageData(0, 0, width, height).data;
    let sum = 0;
    for (let i = 0; i < data.length; i += 4 * 997) sum = (sum * 31 + data[i] + data[i + 1] * 7 + data[i + 2] * 13) % 1e9;
    return `${width}x${height}:${sum}`;
  });
}

for (const where of places) for (const browser of browsers) {
  const x = where === "x", width = x ? 1600 : 1280, height = x ? 900 : 800;
  await demoTest(`ladybird crawl ${where}`, { image: x ? "desktop" : "ladybird-browser", timeout: 7_200_000, browser }, async ({ open }) => {
    await mkdir(evidence, { recursive: true });
    const crashes = [], consoleLines = [];
    let tabDied = false;
    const { page, submit } = await open({ prompt: null, viewport: { width, height },
      setup: page => { page.on("console", message => consoleLines.push(message.text())); page.on("crash", () => { tabDied = true; }); } });
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 180_000, polling: 100 });
    const at = (px, py) => framePoint(page, px, py);
    const keys = async (...pressed) => { for (const key of pressed) { await page.keyboard.press(key); await delay(150); } };
    const type = async text => { for (const c of text) await page.keyboard.press(shifted[c] ? `Shift+${shifted[c]}` : c); };
    const load = async site => { await keys("Control+l"); await delay(300); await type(site); await keys("Enter"); };
    // Until the frame has not changed for 2 s, or most milliseconds.
    const settle = async (most = 20_000) => {
      let last = "", same = 0;
      for (const end = Date.now() + most; Date.now() < end && same < 4; await delay(500)) {
        const now = await frameSample(page);
        same = now === last ? same + 1 : 0;
        last = now;
      }
    };
    // Ladybird: on X by its key, maximized; on the page by the shell it left.
    const start = async url => {
      if (x) {
        await page.mouse.move(...await at(800, 700));
        await keys("Control+Alt+b");
        await delay(15_000);
        await keys("Control+Alt+f");
      } else submit(`ladybird ${url}`).catch(() => {});
      await settle(60_000);
    };
    if (x) {
      await delay(20_000);
      await start();
    } else await settle(60_000);
    let seen = 0;
    // A step, then whether Ladybird lives; a crash is kept and Ladybird starts again.
    const step = async (site, name, action) => {
      await action();
      await settle();
      if (tabDied) throw new Error(`the tab died: ${site}, ${name}`);
      const traps = consoleLines.slice(seen).filter(line => trap.test(line));
      seen = consoleLines.length;
      if (traps.length === 0 && (x || await page.evaluate(() => __dolly.transport.graphicsActive()))) return true;
      const shot = `${evidence}${where}-${browser}-crash-${crashes.length + 1}.png`;
      await page.screenshot({ path: shot });
      if (!x) await page.waitForFunction(() => !__dolly.transport.graphicsActive(), null, { timeout: 30_000 }).catch(() => {});
      const terminal = x ? "" : await page.evaluate(() => __dolly.visibleTerminalText()).catch(() => "");
      crashes.push({ site, step: name, traps: traps.map(line => line.slice(0, 4000)), terminal: terminal.split("\n").slice(-25).join("\n"), shot });
      console.log(`CRASH ${where} ${browser}: ${site}, ${name}: ${traps[0]?.split("\n")[0] ?? "the window went"}`);
      await start(site.startsWith("https:") ? site : sites[0]);
      return false;
    };
    const report = () => writeFile(`${evidence}${where}-${browser}.json`, JSON.stringify(crashes, null, 2));
    try {
      for (const site of sites) {
        const started = performance.now();
        const steps = [
          ["load", () => load(site)],
          ["the wheel", async () => { await page.mouse.move(...await at(width / 2, height / 2)); for (let i = 0; i < 6; i++) await page.mouse.wheel(0, 120), await delay(100); }],
          ["Page Down, End, Home", () => keys("PageDown", "PageDown", "End", "Home")],
          ["three clicks in the page", async () => {
            for (const [px, py] of [[0.25, 0.3], [0.5, 0.5], [0.7, 0.75]]) {
              await page.mouse.move(...await at(width * px, height * py));
              await delay(200);
              await page.mouse.down();
              await delay(100);
              await page.mouse.up();
              await delay(1500);
            }
          }],
          ["the site again", () => load(site)],
          ["a link by Tab and Enter", () => keys("Tab", "Tab", "Tab", "Enter")],
          ["back", () => keys("Alt+ArrowLeft")],
          ["forward", () => keys("Alt+ArrowRight")],
          ["back again", () => keys("Alt+ArrowLeft")],
          ["find, and typing", async () => { await keys("Control+f"); await type("the"); await keys("Enter", "Enter", "Escape", "Tab"); await type("ladybird"); await keys("Escape"); }],
          ["zoom", () => keys("Control+Equal", "Control+Equal", "Control+Minus", "Control+Minus", "Control+Minus", "Control+Digit0")],
          ["resize", async () => {
            if (x) { await keys("Control+Alt+f"); await delay(3000); await keys("Control+Alt+f"); return; }
            await page.setViewportSize({ width: 960, height: 640 });
            await settle();
            await page.setViewportSize({ width, height });
          }],
        ];
        for (const [name, action] of steps) if (!await step(site, name, action)) break;
        console.log(`${where} ${browser}: ${site} in ${((performance.now() - started) / 1000).toFixed(0)} s`);
      }
      await step("(any)", "a second tab, then closed", async () => { await keys("Control+t"); await settle(30_000); await keys("Control+w"); });
      await step("(any)", "quit and start again", async () => {
        await keys(x ? "Control+Alt+w" : "Control+q");
        await delay(5000);
        await start(sites[0]);
      });
    } finally {
      await report();
    }
    console.log(`ladybird crawl ${where} ${browser}: ${sites.length} sites, ${crashes.length} crashes` +
      crashes.map(crash => `\n  ${crash.site}, ${crash.step}: ${crash.traps[0]?.split("\n")[0] ?? "the window went"}`).join(""));
    assert.equal(crashes.length, 0, `${crashes.length} crashes; ${evidence}${where}-${browser}.json`);
  });
}
