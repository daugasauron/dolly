// From a key to its letter on the page: the Mojo terminal alone (image terminal), in shakira's
// room with its other programs, and in the room by itself. The page's own clock, from keydown to the first
// animation frame that shows the letter.
// Usage: [DOLLY_BROWSER=firefox] node demos/shakira/test/keys-browser.mjs [terminal|shakira ...]
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const images = process.argv.length > 2 ? process.argv.slice(2) : ["terminal", "shakira"];
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
const at = (sorted, part) => Math.round(sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * part))]);

for (const browser of browsers) for (const image of images) await demoTest(`keys in ${image}`, { image, webgpu: "window", browser,
  launch: launch[browser], timeout: 300_000 }, async ({ open }) => {
  const { page } = await open({ prompt: null, viewport: { width: 2560, height: 1440 } });
  await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 120_000, polling: 100 });
  await delay(image === "shakira" ? 45_000 : 8000);
  const leader = async key => { await page.keyboard.press("`"); await page.keyboard.press(key); await delay(300); };
  // The cursor is the only solid block in the accent colour: a letter is there once its place no longer looks as before.
  await page.evaluate(() => {
    const source = document.querySelector("#gpu-display"), canvas = new OffscreenCanvas(source.width, source.height);
    const context = canvas.getContext("2d", { willReadFrequently: true });
    const look = (x, y, w, h) => { context.drawImage(source, x, y, w, h, 0, 0, w, h); return context.getImageData(0, 0, w, h).data; };
    let before, box, pressed = 0;
    globalThis.keyTimes = [];
    addEventListener("keydown", () => { pressed ||= performance.now(); }, true);
    globalThis.watchKeys = () => {
      const w = source.width, h = source.height, all = look(0, 0, w, h);
      const accent = (x, y) => { const i = (y * w + x) * 4; return all[i] > 200 && all[i + 1] > 170 && all[i + 2] < 140; };
      const solid = (x, y) => { for (let v = 0; v < 9; v++) for (let u = 0; u < 5; u++) if (!accent(x + u, y + v)) return false; return true; };
      for (let y = 0; y < h - 9; y++) for (let x = 0; x < w - 5; x++) if (accent(x, y) && solid(x, y)) {
        box = [x, y, 6, 10]; before = look(...box); pressed = 0; return box;
      }
      return null;
    };
    const step = () => {
      if (pressed && before) {
        const after = look(...box);
        let count = 0;
        for (let i = 0; i < after.length; i += 4) if (Math.abs(after[i] - before[i]) + Math.abs(after[i + 1] - before[i + 1]) > 80) count++;
        if (count > 12) { keyTimes.push(performance.now() - pressed); before = null; }
      }
      requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  });
  const measure = async name => {
    await page.keyboard.type("clear"); await page.keyboard.press("Enter");
    await delay(3000);
    await page.evaluate(() => { keyTimes.length = 0; });
    for (let n = 0; n < 40; n++) {
      if (!await page.evaluate(() => watchKeys())) { await page.screenshot({ path: "build/keys-failed.png" }); throw new Error(`${name}: no cursor is seen`); }
      await page.keyboard.press("abcdefghij"[n % 10]);
      await page.waitForFunction(n => keyTimes.length > n, n, { timeout: 10_000, polling: 20 });
      await delay(120);
    }
    const { times, stats, seconds } = await page.evaluate(async () => {
      const before = { ...__dolly.gpu.stats }, start = performance.now();
      await new Promise(resolve => setTimeout(resolve, 3000));
      return { times: [...keyTimes].sort((a, b) => a - b), seconds: (performance.now() - start) / 1000,
        stats: Object.fromEntries(["frames", "presents", "dispatches", "packetBytes"].map(key => [key, __dolly.gpu.stats[key] - before[key]])) };
    });
    console.log(`${browser}, ${name}: ${times.length} keys, median ${at(times, 0.5)} ms, nine of ten within ${at(times, 0.9)} ms, worst ${at(times, 1)} ms;`,
      `at rest ${(stats.presents / seconds).toFixed(0)} pictures and ${(stats.packetBytes / seconds / 1e6).toFixed(1)} MB a second`);
  };
  if (image !== "shakira") return measure("the terminal alone");
  await leader("4");
  await measure("the terminal on the flat desktop, four programs");
  await leader(" "); await leader("h"); await delay(1500);
  await measure("the terminal in the room, four programs");
  for (const other of ["1", "1", "1"]) { await leader(other); await leader("q"); await delay(8000); }
  await leader("h"); await delay(1500);
  await measure("the terminal in the room by itself");
});
