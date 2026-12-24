// A search over 86,595 files of LLVM seen as it goes, on gpu@0 with a real adapter: what is typed is searched for at each key, a hit
// opens at its line, the city turns under the pointer or the fingers. Pictures and sweep's own numbers go to SHOTS.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] [PHONE=1] node demos/sweep/test/sweep-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE;
const size = phone ? { width: 412, height: 915 } : { width: Number(process.env.WIDTH ?? 2560), height: Number(process.env.HEIGHT ?? 1440) };
for (const browser of browsers) await demoTest(`sweep${phone ? " on a phone's screen" : ""}`, { image: "sweep", webgpu: "window", browser,
  launch: { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } }[browser], timeout: 400_000 }, async ({ open }) => {
  const began = Date.now();
  const { page, text } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 2.625, hasTouch: true, isMobile: browser === "chromium" } } : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const name = `sweep-${browser}${phone ? "-phone" : ""}`;
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/${name}-${what}.png` }); };
  const presents = () => page.evaluate(() => __dolly.gpu.stats.presents);
  const rate = async what => { const before = await presents(), at = performance.now(); await delay(2000); console.log(`${what}: ${((await presents() - before) / (performance.now() - at) * 1000).toFixed(1)} frames a second`); };
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 180_000, polling: 100 });
    console.log(`from the link to the city: ${Date.now() - began} ms`);
    await delay(900);
    await shot("1-first");
    await rate("a search");
    await delay(8000);
    await page.keyboard.press("Escape");
    await delay(1500);
    await shot("2-dark");
    await page.keyboard.type("mutex", { delay: 140 });
    await delay(1300);
    await shot("3-half");
    await delay(2500);
    await shot("4-whole");
    if (phone) {
      const touch = await page.context().newCDPSession(page).catch(() => null);
      const fingers = (type, points) => touch?.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
      await fingers("touchStart", [[120, 500], [290, 500]]);
      for (let i = 0; i <= 20; i++) { await fingers("touchMove", [[120 - i * 4, 500 + i], [290 + i * 4, 500 - i]]); await delay(16); }
      await fingers("touchEnd", []);
    } else {
      await page.mouse.move(1300, 800); await page.mouse.down(); await page.mouse.move(1000, 700, { steps: 30 }); await page.mouse.up();
      for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, -120); await delay(60); }
    }
    await rate("moving");
    await shot("5-near");
    await page.keyboard.press("Tab");
    await delay(1800);
    await page.keyboard.press("Enter");
    await delay(1200);
    await shot("6-open");
    await page.keyboard.press("Escape");
    await page.keyboard.press("F2");
    await delay(3500);
    await shot("6b-pulse");
    await page.keyboard.press("F2");
    await page.keyboard.press("Control+c");
    await delay(2500);
    await page.keyboard.type("tail -n 8 /tmp/times\n", { delay: 20 });
    await delay(1500);
    const told = await text();
    console.log(told);
    const [, read, matches] = /the last search, mutex read (\d+) files[^:]*: (\d+)\s+in/.exec(told) ?? [];
    assert.ok(Number(read) > 80_000 && Number(matches) > 0, "what was typed is searched for in every file");
    await shot("7-numbers");
    console.log("gpu", JSON.stringify(await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height, ...__dolly.gpu.stats }))));
  } catch (error) { await shot("failed"); throw error; }
});
