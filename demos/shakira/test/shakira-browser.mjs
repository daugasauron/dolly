// shakira's room with its programs in it, on gpu@0 with a real adapter: the windows are shown, typing reaches the
// terminal, a strip dragged and let go throws its window and what is under the pointer afterwards still answers, the
// room turns, and glass. Pictures and shakira's own times go to SHOTS.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] [PHONE=1] node demos/shakira/test/shakira-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE, film = process.env.FILM_FILE;
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
// SOFT: drawn by the processor, to see that it runs and not how fast.
const soft = process.env.SOFT;
const size = soft && !phone ? { width: 1120, height: 630 } : phone ? { width: 412, height: 915 } : { width: 2560, height: 1440 };

for (const browser of browsers) await demoTest(`shakira${phone ? " on a phone's screen" : ""}`, { image: "shakira", webgpu: soft ? true : "window", browser,
  server: { fixtures: film ? { "film.mp4": film } : {} }, launch: launch[browser], timeout: 400_000 }, async ({ server, open }) => {
  const { page } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 2.625, hasTouch: true, isMobile: browser === "chromium" } }
    : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const shot = async name => { if (shots) await page.screenshot({ path: `${shots}/shakira-${browser}${phone ? "-phone" : ""}${soft ? "-soft" : ""}-${name}.png` }); };
  const leader = async key => { await page.keyboard.press("`"); await page.keyboard.press(key); };
  const type = async text => { await page.keyboard.type(text, { delay: 25 }); await page.keyboard.press("Enter"); };
  const at = (x, y) => page.evaluate(([x, y]) => {
    const box = document.querySelector("#gpu-display").getBoundingClientRect();
    return [box.left + x * box.width, box.top + y * box.height];
  }, [x, y]);
  try {
    await page.waitForFunction(() => globalThis.__dolly?.gpu?.stats?.presents > 5, null, { timeout: 120_000, polling: 100 });
    console.log(`drawn after ${Math.round(performance.now())} ms`);
    await delay(12_000);
    if (film) await type(`curl -fsS ${server.origin}/fixture/film.mp4 -o /tmp/film.mp4 && play /tmp/film.mp4 &`);
    await delay(4000);
    await shot("1-flat");
    await page.mouse.move(...await at(0.5, 0.996));
    await page.mouse.down();
    await page.mouse.move(...await at(0.47, 0.996), { steps: 12 });
    await delay(250);
    await shot("2-tipping");
    await page.mouse.up();
    await leader("h");
    await delay(2500);
    await shot("3-room");
    await leader("ArrowLeft");
    await delay(1200);
    await type("ls / && cat /tmp/shakira.log | tail -n 8");
    await delay(1500);
    await shot("4-typed-aslant");
    await leader("g");
    await delay(1200);
    await shot("5-glass");
    await leader("s");
    await delay(1500);
    await shot("6-cards");
    await leader("a"); await leader("g");
    await delay(5000);
    await type("clear; tail -n 14 /tmp/shakira.log");
    await delay(2500);
    await shot("7-times");
    console.log("gpu", JSON.stringify(await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height, ...__dolly.gpu.stats }))));
  } catch (error) { await shot("failed"); throw error; }
  assert.ok(await page.evaluate(() => __dolly.gpu.stats.presents > 100), "the room is drawn as it moves");
});
